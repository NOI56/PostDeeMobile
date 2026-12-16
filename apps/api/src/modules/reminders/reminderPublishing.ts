import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { NotifyPostReminder } from '../notifications/reminderNotifier.js';
import type { ReminderPublishRow, ReminderPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { Platform, PostStore, QueuedPost } from '../posts/postStore.js';
import { findSocialAccountForTarget } from '../socialConnections/socialAccountTargets.js';
import {
  SocialAccountLockedError,
  isReminderConnection,
  type SocialConnectionStore
} from '../socialConnections/socialConnectionStore.js';
import { canSchedulePosts, readSocialAccountSetLimit } from '../subscriptions/subscriptionEntitlements.js';
import type { ReadOwnerSocialAccountSetLimit } from '../subscriptions/socialAccountSetLimit.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { aggregateFinalPlatformResults } from '../../workers/interruptedPublishRecovery.js';
import { socialAccountLockedPublishError } from '../../workers/publishWorker.js';
import { paidPlanRequiredPublishError, type ReadOwnerPlan } from '../../workers/scheduledPublishPlan.js';
import {
  reminderChannelRemovedError,
  reminderExpiredError,
  reminderExpiryMs,
  reminderNotSentError
} from './reminderChannels.js';

/**
 * Reminder posts (reminder channels, publishProvider REMINDER). Nobody posts
 * them: when one is due this runner checks the owner, the plan, the account
 * set and the reminder channel the post is bound to, then in ONE
 * compare-and-set moves the post QUEUED -> PUBLISHING and marks its rows
 * pushed (expiring 7 days later), and only then sends one push. The member
 * answers POSTED or NOT_POSTED in the app (reminderRoutes.ts); a row nobody
 * answers expires. A post settles once every row is final, without a result
 * push (the member gave the result).
 *
 * Refunds (owner decision 2026-12-16): a reminder PostDee could not deliver
 * (owner unavailable, the plan no longer allows the scheduled post, the bound
 * reminder channel removed, its set locked) fails refundable and its post
 * unit goes back; NOT_POSTED and EXPIRED are not refunded.
 *
 * It runs on the memory scheduler's poll, beside PostProxy's outbox or alone
 * (app.ts). It never calls a posting provider and never reads their rows.
 */
export type ReminderPublishing = {
  runOnce: () => Promise<void>;
  notifyDueOnce: () => Promise<void>;
  expireOnce: () => Promise<void>;
  settlePost: SettleReminderPost;
};

export type SettleReminderPost = (postId: string, userId: string) => Promise<void>;

const isOwnerUnavailableError = (error: unknown) =>
  error instanceof UploadSessionConflictError ||
  (error instanceof ManagedUploadServiceError && error.code === 'ACCOUNT_DELETION_IN_PROGRESS');

const bestEffort = async (operation: () => Promise<unknown>, monitoringOperation?: string) => {
  try {
    await operation();
  } catch (error) {
    if (monitoringOperation) reportMonitoringError(error, { operation: monitoringOperation });
  }
};

// Sets a reminder post's final status once every selected platform has a
// final row. Rows PostDee could not deliver (`refundable`) get their post
// unit back first; a refund that cannot be stored leaves the post waiting for
// the next settle. The status write is a compare-and-set, so any number of
// callers is safe. No push: the member gave the result.
export const createReminderPostSettler = ({
  postStore,
  reminderStore,
  onPostSettled
}: {
  postStore: Pick<PostStore, 'findOwned' | 'finalizeProviderPublish' | 'refundProviderPlatform'>;
  reminderStore: Pick<ReminderPublishStore, 'listForPost'>;
  onPostSettled?: (postId: string) => Promise<void>;
}): SettleReminderPost => {
  const { finalizeProviderPublish, refundProviderPlatform } = postStore;
  if (!finalizeProviderPublish) throw new Error('Settling reminder posts requires post finalization');
  const refundUndelivered = async (post: QueuedPost, rows: ReminderPublishRow[]) => {
    if (!refundProviderPlatform) return true;
    try {
      for (const row of rows) {
        if (row.status !== 'FAILED' || !row.refundable || post.refundedPlatforms?.includes(row.platform)) continue;
        await refundProviderPlatform({ postId: post.id, userId: post.userId, platform: row.platform });
      }
      return true;
    } catch (error) {
      reportMonitoringError(error, { operation: 'reminders.refund' });
      return false;
    }
  };
  return async (postId, userId) => {
    const post = await postStore.findOwned({ postId, userId });
    if (!post || post.publishProvider !== 'REMINDER' ||
        (post.status !== 'QUEUED' && post.status !== 'PUBLISHING')) return;
    const rows = await reminderStore.listForPost(postId);
    const results = [...new Set(post.platforms)].map((platform) => rows.find((row) => row.platform === platform));
    if (results.length === 0 ||
        results.some((row) => !row || (row.status !== 'PUBLISHED' && row.status !== 'FAILED'))) return;
    const finalRows = results as ReminderPublishRow[];
    if (!await refundUndelivered(post, finalRows)) return;
    const { status, publishedAt } = aggregateFinalPlatformResults(finalRows.map((row) => ({
      status: row.status,
      ...(row.status === 'PUBLISHED' && row.confirmedAt ? { publishedAt: row.confirmedAt } : {})
    })));
    if (!await finalizeProviderPublish({ postId, status, ...(publishedAt ? { publishedAt } : {}) })) return;
    await bestEffort(async () => { await onPostSettled?.(postId); });
  };
};

class RetryLaterError extends Error {}

export const createReminderPublishing = ({
  postStore,
  reminderStore,
  socialConnectionStore,
  notify,
  settlePost,
  assertOwnerActive,
  runWithOwnerLifetime,
  readOwnerPlan,
  readAccountSetLimit,
  multiAccountEnabled = false,
  now = () => new Date(),
  batchSize = 50,
  settleSweepIntervalMs = 10 * 60_000,
  settleSweepLookbackMs = 2 * 24 * 60 * 60_000
}: {
  postStore: Pick<PostStore, 'findOwned'>;
  reminderStore: ReminderPublishStore;
  socialConnectionStore: Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'>;
  notify: NotifyPostReminder;
  settlePost: SettleReminderPost;
  assertOwnerActive: (ownerId: string) => Promise<void>;
  runWithOwnerLifetime: RunWithActiveOwner;
  // The plan for scheduled posts (with the renewal grace the other runners
  // use). Missing: no plan check.
  readOwnerPlan?: ReadOwnerPlan;
  readAccountSetLimit?: ReadOwnerSocialAccountSetLimit;
  multiAccountEnabled?: boolean;
  now?: () => Date;
  batchSize?: number;
  settleSweepIntervalMs?: number;
  settleSweepLookbackMs?: number;
}): ReminderPublishing => {
  const limit = Math.max(1, Math.floor(batchSize));
  const nowIso = () => now().toISOString();

  // `work` never throws (it would keep the owner's operation ticket).
  const withOwner = async (userId: string, work: () => Promise<void>): Promise<
    { status: 'done' } | { status: 'owner_unavailable' } | { status: 'error'; error: unknown }
  > => {
    try {
      return await runWithOwnerLifetime(userId, async () => {
        try {
          await assertOwnerActive(userId);
        } catch (error) {
          if (isOwnerUnavailableError(error)) return { status: 'owner_unavailable' as const };
          return { status: 'error' as const, error };
        }
        try {
          await work();
          return { status: 'done' as const };
        } catch (error) {
          return { status: 'error' as const, error };
        }
      });
    } catch (error) {
      return isOwnerUnavailableError(error) ? { status: 'owner_unavailable' } : { status: 'error', error };
    }
  };

  const readPlan = async (userId: string): Promise<SubscriptionPlan | undefined> => {
    if (!readOwnerPlan) return undefined;
    try {
      return await readOwnerPlan(userId);
    } catch {
      throw new RetryLaterError('plan unavailable');
    }
  };

  const readLimit = async (userId: string, plan: SubscriptionPlan) => {
    if (!readAccountSetLimit) return multiAccountEnabled ? readSocialAccountSetLimit(plan, true) : 1;
    try {
      return await readAccountSetLimit(userId, plan);
    } catch {
      throw new RetryLaterError('account set limit unavailable');
    }
  };

  // Why PostDee cannot deliver this platform's reminder, else undefined: the
  // reminder channel the post is bound to was removed (or replaced), or its
  // set is locked for the plan.
  const readChannelRefusal = async (post: QueuedPost, platform: Platform, accountLimit: number | undefined) => {
    const accountId = post.platformTargets?.[platform]?.accountId;
    if (!accountId) return reminderChannelRemovedError;
    try {
      const connection = await findSocialAccountForTarget(socialConnectionStore, {
        userId: post.userId, platform, accountId, ...(accountLimit !== undefined ? { accountLimit } : {})
      });
      return connection && isReminderConnection(connection) ? undefined : reminderChannelRemovedError;
    } catch (error) {
      if (error instanceof SocialAccountLockedError) return socialAccountLockedPublishError;
      throw new RetryLaterError('accounts unavailable');
    }
  };

  const failUnsent = async (row: Pick<ReminderPublishRow, 'postId' | 'platform'>, errorMessage: string, lastError: string) =>
    reminderStore.failUnsent({ postId: row.postId, platform: row.platform, errorMessage, lastError });

  // One due post, under its owner's lock.
  const notifyPost = async (postId: string, userId: string, platforms: Platform[]) => {
    const post = await postStore.findOwned({ postId, userId });
    if (!post) {
      // The post is gone (deleted); its waiting rows go with it.
      for (const platform of platforms) await reminderStore.deletePending({ postId, platform });
      return;
    }
    // The memory store lists rows of posts that are not due yet.
    if (post.publishProvider !== 'REMINDER' || post.status !== 'QUEUED' ||
        (post.scheduledAt !== undefined && Date.parse(post.scheduledAt) > now().getTime())) return;
    const waiting = (await reminderStore.listForPost(postId)).filter((row) =>
      row.status === 'PENDING' && !row.notifiedAt && post.platforms.includes(row.platform));
    if (waiting.length === 0) return;

    const plan = await readPlan(userId);
    if (plan !== undefined && post.scheduledAt !== undefined && !canSchedulePosts(plan)) {
      for (const row of waiting) await failUnsent(row, paidPlanRequiredPublishError, 'the paid plan ended before the post time');
      await settlePost(postId, userId);
      return;
    }
    const accountLimit = plan !== undefined ? await readLimit(userId, plan) : undefined;
    for (const row of waiting) {
      const refusal = await readChannelRefusal(post, row.platform, accountLimit);
      if (refusal) await failUnsent(row, refusal, refusal === reminderChannelRemovedError ? 'reminder channel gone' : 'account set locked');
    }

    const marked = await reminderStore.markNotified({
      postId, userId, ...(post.scheduledAt !== undefined ? { expectedScheduledAt: post.scheduledAt } : {}),
      now: nowIso(), expiresAt: new Date(now().getTime() + reminderExpiryMs).toISOString()
    });
    if (marked.length > 0) {
      await bestEffort(() => notify({ userId, postId, platforms: marked }), 'reminders.push');
    }
    await settlePost(postId, userId);
  };

  const notifyDueOnce = async () => {
    const rows = await reminderStore.listDue({ now: nowIso(), limit });
    const posts = new Map<string, { userId: string; platforms: Platform[] }>();
    for (const row of rows) {
      const entry = posts.get(row.postId) ?? { userId: row.userId, platforms: [] };
      entry.platforms.push(row.platform);
      posts.set(row.postId, entry);
    }
    let failure: unknown;
    for (const [postId, { userId, platforms }] of posts) {
      const result = await withOwner(userId, () => notifyPost(postId, userId, platforms));
      if (result.status === 'owner_unavailable') {
        // The owner cannot be served (being deleted): nothing was pushed.
        for (const platform of platforms) {
          await bestEffort(() => failUnsent({ postId, platform }, reminderNotSentError, 'owner unavailable'));
        }
        await bestEffort(() => settlePost(postId, userId));
      } else if (result.status === 'error' && !(result.error instanceof RetryLaterError)) {
        failure ??= result.error;
        reportMonitoringError(result.error, { operation: 'reminders.notify' });
      }
    }
    // eslint-disable-next-line @typescript-eslint/only-throw-error -- rethrows the first caught failure unchanged
    if (failure !== undefined) throw failure;
  };

  const expireOnce = async () => {
    const at = nowIso();
    const rows = await reminderStore.listExpired({ now: at, limit });
    let failure: unknown;
    for (const row of rows) {
      const result = await withOwner(row.userId, async () => {
        const changed = await reminderStore.finish({
          postId: row.postId, platform: row.platform, result: 'EXPIRED', at, errorMessage: reminderExpiredError
        });
        if (changed) await settlePost(row.postId, row.userId);
      });
      if (result.status === 'error') {
        failure ??= result.error;
        reportMonitoringError(result.error, { operation: 'reminders.expire' });
      }
    }
    // eslint-disable-next-line @typescript-eslint/only-throw-error -- rethrows the first caught failure unchanged
    if (failure !== undefined) throw failure;
  };

  // A crash between a row result and the post status: settle what is left.
  let lastSweepMs: number | undefined;
  const settleSweepOnce = async () => {
    const nowMs = now().getTime();
    if (lastSweepMs !== undefined && nowMs - lastSweepMs < settleSweepIntervalMs) return;
    lastSweepMs = nowMs;
    const posts = await reminderStore.listSettleablePosts({
      finishedSince: new Date(nowMs - settleSweepLookbackMs).toISOString(), limit
    });
    for (const { postId, userId } of posts) {
      await bestEffort(() => settlePost(postId, userId), 'reminders.settle');
    }
  };

  // One run at a time in this process; a caller during a run shares it.
  let active: Promise<void> | undefined;
  const runOnce = () => {
    active ??= (async () => {
      let failure: unknown;
      for (const [operation, name] of [
        [notifyDueOnce, 'notify'], [expireOnce, 'expire'], [settleSweepOnce, 'settle']
      ] as const) {
        try {
          await operation();
        } catch (error) {
          reportMonitoringError(error, { operation: `reminders.${name}` });
          failure ??= error;
        }
      }
      // eslint-disable-next-line @typescript-eslint/only-throw-error -- rethrows the first caught failure unchanged
      if (failure !== undefined) throw failure;
    })().finally(() => { active = undefined; });
    return active;
  };

  return { runOnce, notifyDueOnce, expireOnce, settlePost };
};
