import type { RunWithActiveOwner } from '../modules/account/ownerOperationQueue.js';
import { type PublishNotifier, readDraftPlatforms } from '../modules/notifications/publishNotifier.js';
import type {
  InProcessPendingRow,
  InProcessPublishStore,
  PlatformPublishStore,
  RecordedPlatformPublish
} from '../modules/platformPublishes/platformPublishStore.js';
import type { InterruptedPublishCursor, PostStore } from '../modules/posts/postStore.js';
import { ManagedUploadServiceError } from '../modules/uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../modules/uploads/uploadSessionStore.js';
import { reportMonitoringError } from '../monitoring/sentryMonitoring.js';
import { aggregateFinalPlatformResults, isFinalPlatformRecord } from './interruptedPublishRecovery.js';
import {
  publicPublishOutcomeUnknownErrorMessage,
  readPublicPublishFailureMessage,
  type PlatformPublisher,
  type PlatformPublishResultCheck
} from './publishWorker.js';
import { returnUnsentPostUnits } from './unsentPostUnits.js';

/**
 * Finishes posts of the in-process publisher (PostPeer, which the free plan
 * uses; PUBLISH_QUEUE=memory) whose result was not known when the publish
 * call ended. Runs from the in-process scheduler, next to the due-post loop.
 *
 * - Result checks: a platform PostPeer accepted but had not finished is saved
 *   PUBLISHING with PostPeer's post id before the publish call waits
 *   (InProcessPublishStore.markAccepted). Once that wait ends, this reads
 *   PostPeer's status (GET, read-only): every minute for the first 15
 *   minutes after PostPeer accepted it, every 5 minutes until 2 hours, then
 *   every 10 minutes. Published: PUBLISHED with the same receipt as a
 *   publish call. Failed: FAILED with the public failure message and its
 *   post unit back (it never reached the platform). No final status 24 hours
 *   after acceptance: FAILED as unconfirmed, unit kept (it may be there).
 * - Interrupted publishes: a post claimed more than 15 minutes ago that is
 *   still PUBLISHING (a restart or deploy stopped its publish call). Each
 *   platform with neither a provider id nor a final result ends FAILED as
 *   unconfirmed, unit kept: the create request may have reached PostPeer.
 *   15 minutes is far beyond the longest publish call (creates time out
 *   after 60 s and the wait after 2 minutes), so a publish still running on
 *   an overlapping instance during a deploy is never decided here. The claim
 *   time is the post's updatedAt, which nothing else moves while PUBLISHING.
 * - Once every platform of a post is final: the post status (compare-and-set
 *   from PUBLISHING, so it happens once), the one result push, and the
 *   scheduler's settled follow-up (the in-memory queue drops the job).
 *
 * Every write is a compare-and-set, so a repeated or concurrent run never
 * finishes a platform twice. Work for one owner runs inside the owner's
 * operation lifetime with the owner-active check; an owner being deleted is
 * skipped. Rows with any other unexpected state are left for an operator.
 */

export const inProcessStalePublishMs = 15 * 60_000;
export const inProcessResultGiveUpMs = 24 * 60 * 60_000;
export const inProcessResultWorkIntervalMs = 30_000;
const ownerUnavailableRetryMs = 60_000;

// How long after a check the next one waits, by the time since PostPeer
// accepted the post.
export const readInProcessResultCheckDelayMs = (sinceAcceptedMs: number) =>
  sinceAcceptedMs < 15 * 60_000 ? 60_000 : sinceAcceptedMs < 2 * 60 * 60_000 ? 5 * 60_000 : 10 * 60_000;

export type InProcessPublishResults = {
  // Both passes, at most once per inProcessResultWorkIntervalMs. Never throws.
  runOnce: () => Promise<void>;
  checkDueResultsOnce: () => Promise<void>;
  // Returns how many interrupted posts were left for an operator.
  recoverInterruptedOnce: () => Promise<{ unhandled: number }>;
  // Sets the post's final status and sends the one push once every platform
  // is final; true only for the call that did.
  settlePost: (postId: string, userId: string) => Promise<boolean>;
};

type OwnerWorkResult = 'done' | 'owner_unavailable' | 'error';

const isOwnerUnavailableError = (error: unknown) =>
  error instanceof UploadSessionConflictError ||
  (error instanceof ManagedUploadServiceError && error.code === 'ACCOUNT_DELETION_IN_PROGRESS');

// Internal only (providerLastError), never shown to members.
const describeError = (error: unknown) =>
  error instanceof Error ? `${error.name}: ${error.message}` : 'unknown error';

export const createInProcessPublishResults = ({
  postStore,
  platformPublishStore,
  checkResult,
  notifier,
  onPostSettled,
  runWithActiveOwner,
  assertOwnerActive,
  now = () => new Date().toISOString(),
  batchSize = 50,
  maxConcurrentOwners = 4
}: {
  postStore: PostStore;
  platformPublishStore: PlatformPublishStore;
  checkResult: NonNullable<PlatformPublisher['checkResult']>;
  notifier: PublishNotifier;
  onPostSettled?: (postId: string) => Promise<void>;
  runWithActiveOwner?: RunWithActiveOwner;
  assertOwnerActive?: (ownerId: string) => Promise<void>;
  now?: () => string;
  batchSize?: number;
  maxConcurrentOwners?: number;
}): InProcessPublishResults => {
  const store: InProcessPublishStore | undefined = platformPublishStore.inProcess;
  const { listForPostIds } = platformPublishStore;
  const { listInterruptedPublishes } = postStore;
  if (!store || !listForPostIds || !listInterruptedPublishes) {
    throw new Error('In-process result checks require waiting rows, readable results and interrupted post reads');
  }
  const limit = Math.max(1, Math.floor(batchSize));
  const ownerLimit = Math.max(1, Math.floor(maxConcurrentOwners));
  const nowMs = () => Date.parse(now());
  const isoIn = (delayMs: number) => new Date(nowMs() + delayMs).toISOString();
  let nextRunAtMs = 0;
  let recoveryCursor: InterruptedPublishCursor | undefined;

  const bestEffort = async (operation: () => Promise<unknown>) => {
    try {
      await operation();
    } catch {
      // A push or queue bookkeeping must not change a stored result.
    }
  };

  // `work` runs inside the owner's operation lifetime, after the owner-active
  // check. Its errors are caught inside, so they never retain the owner's
  // operation ticket.
  const withOwner = async (userId: string, work: () => Promise<void>): Promise<OwnerWorkResult> => {
    const run = async (): Promise<OwnerWorkResult> => {
      try {
        await assertOwnerActive?.(userId);
        await work();
        return 'done';
      } catch (error) {
        if (isOwnerUnavailableError(error)) return 'owner_unavailable';
        reportMonitoringError(error, { operation: 'publishing.resultCheck' });
        return 'error';
      }
    };
    try {
      return runWithActiveOwner ? await runWithActiveOwner(userId, run) : await run();
    } catch (error) {
      // Admission refused: the owner is being deleted or busy.
      if (isOwnerUnavailableError(error)) return 'owner_unavailable';
      reportMonitoringError(error, { operation: 'publishing.resultCheck' });
      return 'error';
    }
  };

  // [notify] false ends the post without a push: a post stuck since long
  // before this check existed (a day or more) gets its final status quietly
  // instead of a late "not confirmed" push about an old post.
  const settlePost = async (postId: string, userId: string, { notify = true }: { notify?: boolean } = {}) => {
    const post = await postStore.findOwned({ postId, userId });
    if (!post || post.status !== 'PUBLISHING' || post.publishProvider !== undefined) return false;
    const records = (await listForPostIds([postId])).filter((record) => record.postId === postId);
    const results = [...new Set(post.platforms)].map((platform) =>
      records.find((record) => record.platform === platform));
    if (results.length === 0 || !results.every(isFinalPlatformRecord)) return false;
    const finalResults = results as RecordedPlatformPublish[];
    const { status, publishedAt } = aggregateFinalPlatformResults(finalResults);
    if (!await postStore.finalizeInterruptedPublish({ postId, status, ...(publishedAt ? { publishedAt } : {}) })) {
      return false;
    }
    const failed = finalResults.filter((record) => record.status === 'FAILED');
    const unconfirmed = failed.filter((record) => record.errorMessage === publicPublishOutcomeUnknownErrorMessage);
    const draftPlatforms = readDraftPlatforms(finalResults);
    if (notify) await bestEffort(() => notifier.notifyPublishResult({
      userId, postId, outcome: status,
      ...(failed.length > 0 ? { failedPlatforms: failed.map((record) => record.platform) } : {}),
      ...(unconfirmed.length > 0 ? { unconfirmedPlatforms: unconfirmed.map((record) => record.platform) } : {}),
      ...(draftPlatforms.length > 0 ? { draftPlatforms } : {})
    }));
    await bestEffort(async () => { await onPostSettled?.(postId); });
    return true;
  };

  const readCheck = async (row: InProcessPendingRow, platformSettings: Parameters<typeof checkResult>[0]['platformSettings']) => {
    try {
      return {
        check: await checkResult({
          userId: row.userId, postId: row.postId, platform: row.platform, providerPostId: row.providerPostId,
          ...(platformSettings ? { platformSettings } : {})
        })
      };
    } catch (error) {
      return { error };
    }
  };

  const checkRow = async (row: InProcessPendingRow) => {
    const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
    if (!post || post.status !== 'PUBLISHING' || post.publishProvider !== undefined ||
        !post.platforms.includes(row.platform)) {
      return;
    }
    const key = { postId: row.postId, platform: row.platform, providerPostId: row.providerPostId };
    const read: { check?: PlatformPublishResultCheck; error?: unknown } = await readCheck(row, post.platformSettings);
    const check = read.check;
    if (check?.status === 'PUBLISHED') {
      if (await store.complete({
        ...key,
        outcome: {
          status: 'PUBLISHED',
          ...(check.externalPostId ? { externalPostId: check.externalPostId } : {}),
          deliveryOutcome: check.deliveryOutcome,
          publishedAt: check.publishedAt
        }
      })) {
        await settlePost(row.postId, row.userId);
      }
      return;
    }
    if (check?.status === 'FAILED') {
      // Reported for sure: it never reached the platform, so its unit goes back.
      if (await store.complete({
        ...key,
        outcome: { status: 'FAILED', errorMessage: readPublicPublishFailureMessage(check.error, row.platform) },
        refundable: true,
        lastError: describeError(check.error)
      })) {
        await returnUnsentPostUnits({ postStore, postId: row.postId, userId: row.userId, platforms: [row.platform] });
        await settlePost(row.postId, row.userId);
      }
      return;
    }
    const acceptedMs = Date.parse(row.providerAcceptedAt ?? row.providerNextAttemptAt ?? '');
    const sinceAcceptedMs = Number.isFinite(acceptedMs) ? nowMs() - acceptedMs : 0;
    if (sinceAcceptedMs >= inProcessResultGiveUpMs) {
      // It may have been published: never refunded.
      if (await store.complete({
        ...key,
        outcome: { status: 'FAILED', errorMessage: publicPublishOutcomeUnknownErrorMessage },
        lastError: 'unconfirmed: no final result within 24 hours'
      })) {
        await settlePost(row.postId, row.userId);
      }
      return;
    }
    await store.scheduleCheck({
      ...key,
      attempts: row.providerAttempts + 1,
      nextCheckAt: isoIn(readInProcessResultCheckDelayMs(sinceAcceptedMs)),
      ...(read.error !== undefined ? { lastError: describeError(read.error) } : {})
    });
  };

  // A bounded pool over owners; each owner's rows run one after another
  // inside one owner lifetime.
  const runForOwners = async <Item extends { userId: string }>(
    items: Item[],
    work: (item: Item) => Promise<void>,
    onOwnerUnavailable: (item: Item) => Promise<void>
  ) => {
    const byOwner = new Map<string, Item[]>();
    for (const item of items) byOwner.set(item.userId, [...(byOwner.get(item.userId) ?? []), item]);
    const owners = [...byOwner.entries()];
    let next = 0;
    const worker = async () => {
      while (next < owners.length) {
        const [userId, ownerItems] = owners[next];
        next += 1;
        const result = await withOwner(userId, async () => {
          for (const item of ownerItems) {
            try {
              await work(item);
            } catch (error) {
              if (isOwnerUnavailableError(error)) throw error;
              reportMonitoringError(error, { operation: 'publishing.resultCheck' });
            }
          }
        });
        if (result === 'owner_unavailable') {
          for (const item of ownerItems) await onOwnerUnavailable(item).catch(() => undefined);
        }
      }
    };
    await Promise.all(Array.from({ length: Math.min(ownerLimit, owners.length) }, worker));
  };

  const checkDueResultsOnce = async () => {
    const rows = await store.listDueChecks({ now: now(), limit });
    await runForOwners(rows, checkRow, async (row) => {
      // Not a check: the account is being deleted (or busy). Look again later.
      await store.scheduleCheck({
        postId: row.postId, platform: row.platform, providerPostId: row.providerPostId,
        attempts: row.providerAttempts, nextCheckAt: isoIn(ownerUnavailableRetryMs)
      });
    });
  };

  const recoverInterruptedOnce = async () => {
    const posts = await listInterruptedPublishes({
      claimedBefore: new Date(nowMs() - inProcessStalePublishMs).toISOString(), limit,
      ...(recoveryCursor ? { after: recoveryCursor } : {})
    });
    const last = posts.at(-1);
    // Resume after the last post read; a short batch ends the cycle.
    recoveryCursor = last && posts.length >= limit ? { claimedAt: last.claimedAt, id: last.id } : undefined;
    if (posts.length === 0) return { unhandled: 0 };
    const records = await listForPostIds(posts.map((post) => post.id));
    let unhandled = 0;
    let unconfirmed = 0;
    await runForOwners(posts, async (post) => {
      let leftForOperator = false;
      for (const platform of new Set(post.platforms)) {
        const record = records.find((candidate) => candidate.postId === post.id && candidate.platform === platform);
        if (isFinalPlatformRecord(record)) continue;
        // Waiting with PostPeer's id: the result check finishes it.
        if (record?.status === 'PUBLISHING' && record.providerPostId) continue;
        if (!record || record.status === 'PUBLISHING') {
          if (await store.failUnconfirmed({
            postId: post.id, platform, errorMessage: publicPublishOutcomeUnknownErrorMessage,
            lastError: 'unconfirmed: the publish was interrupted before a provider post id was saved'
          })) {
            unconfirmed += 1;
          }
          continue;
        }
        // Any other state (a PENDING row, a result without its receipt) is
        // never guessed.
        leftForOperator = true;
      }
      if (leftForOperator) {
        unhandled += 1;
        return;
      }
      const claimedMs = Date.parse(post.claimedAt);
      const stuckForADay = Number.isFinite(claimedMs) && nowMs() - claimedMs >= inProcessResultGiveUpMs;
      await settlePost(post.id, post.userId, { notify: !stuckForADay });
    }, async () => undefined);
    if (unconfirmed > 0) {
      // Codes and counts only: never owners, posts or provider text.
      console.error('Interrupted publishes ended as unconfirmed', { code: 'PUBLISH_INTERRUPTED_UNCONFIRMED', count: unconfirmed });
    }
    return { unhandled };
  };

  const runOnce = async () => {
    const current = nowMs();
    if (current < nextRunAtMs) return;
    nextRunAtMs = current + inProcessResultWorkIntervalMs;
    for (const [name, step] of [['check', checkDueResultsOnce], ['recover', recoverInterruptedOnce]] as const) {
      try {
        await step();
      } catch (error) {
        reportMonitoringError(error, { operation: `publishing.resultCheck.${name}` });
      }
    }
  };

  return { runOnce, checkDueResultsOnce, recoverInterruptedOnce, settlePost };
};
