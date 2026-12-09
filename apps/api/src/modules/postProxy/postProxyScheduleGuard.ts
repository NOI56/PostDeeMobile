import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { PlatformPublishStore, ProviderPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { Platform, PostStore, QueuedPost } from '../posts/postStore.js';
import { createTikTokDirectPostDisabledError } from '../posts/tikTokDirectSettings.js';
import { findSocialAccountForTarget } from '../socialConnections/socialAccountTargets.js';
import { SocialAccountLockedError, type SocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { canSchedulePosts, readSocialAccountSetLimit } from '../subscriptions/subscriptionEntitlements.js';
import type { ReadOwnerSocialAccountSetLimit } from '../subscriptions/socialAccountSetLimit.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { readPlatformSettingsForPublish } from '../../workers/platformDeliveryOutcome.js';
import { readPublicPublishFailureMessage, socialAccountLockedPublishError } from '../../workers/publishWorker.js';
import { paidPlanRequiredPublishError, type ReadOwnerPlan } from '../../workers/scheduledPublishPlan.js';
import type { PostProxyPostSync } from './postProxyPostSync.js';
import { readPostProxyRowDueMs } from './postProxyPublishing.js';

/**
 * PostProxy holds the schedule, so the checks the in-process worker made when
 * a scheduled post came due run here instead (posts with publishProvider
 * POSTPROXY, whatever SOCIAL_PUBLISHER is now):
 *
 * - The owner's plan no longer allows scheduling (canSchedulePosts, the same
 *   plan read as the old publish-time check): every waiting platform of the
 *   owner's scheduled posts is deleted at PostProxy and fails with
 *   PAID_PLAN_REQUIRED. Nothing reached a platform, so the units used at
 *   creation are returned (once per platform). app.ts gives it the
 *   scheduled-publish readers: a paid plan or bought extra set still ACTIVE
 *   and renewing counts for 24 hours past its stored end, so a late
 *   RevenueCat renewal never cancels a paying member's schedule
 *   (scheduledPublishPlan.ts, socialAccountSetLimit.ts).
 * - The account set a waiting platform is bound to is locked by the plan's
 *   account-set limit: that platform fails with SOCIAL_ACCOUNT_LOCKED, and
 *   its unit is returned.
 * - TIKTOK_DIRECT_POST_ENABLED is off: a waiting TikTok Direct Post is
 *   deleted at PostProxy and fails with the Direct Post message, and its unit
 *   is returned, as the in-process worker refused one at publish time. This
 *   check needs no plan, so it also runs without a plan reader.
 *
 * Which waiting platforms it may still stop: one only in our outbox (also
 * when its time has passed while PostProxy refused creates; no PostProxy call
 * is needed), and one PostProxy holds whose time is still ahead (deleting it
 * needs PostProxy, so not while PostProxy calls are paused). A platform
 * PostProxy holds that is already due is going out and is left alone, as
 * are posts set to publish now (the outbox checks the account set right
 * before it hands one over).
 *
 * Every 10 minutes a cycle walks the owners with a platform due within the
 * next 30 minutes (or overdue in the outbox), a bounded batch per scheduler
 * poll with a short pause between batches, resuming after the last owner
 * checked until a short batch ends the cycle, so each platform is checked at
 * least twice before its time as long as one cycle fits in 15 minutes
 * (about 1,500 such owners); and at once for one owner after a RevenueCat
 * subscription event (all of that owner's waiting platforms). One poll never
 * carries more than one batch, so the guard cannot hold up the outbox. One
 * owner is checked at a time inside its owner lifetime; checks of the same
 * owner in this process run one after another. Failing a row is a compare-and-set, so repeated runs change
 * nothing.
 */
export const postProxyScheduleGuardIntervalMs = 10 * 60_000;
export const postProxyScheduleGuardWindowMs = 30 * 60_000;
// Pause between two batches of one cycle. It spreads a long cycle's database
// reads over the polls instead of running them back to back.
export const postProxyScheduleGuardBatchPauseMs = 30_000;

export type PostProxyScheduleGuard = {
  // The next batch of the current cycle, or the first batch of a new cycle
  // every 10 minutes, when due (called on every scheduler poll).
  runIfDue: () => Promise<void>;
  sweepOnce: () => Promise<void>;
  // One owner now (RevenueCat webhook). Never throws.
  checkOwner: (userId: string) => Promise<void>;
};

type AccountReader = Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'>;

const isOwnerUnavailableError = (error: unknown) =>
  error instanceof UploadSessionConflictError ||
  (error instanceof ManagedUploadServiceError && error.code === 'ACCOUNT_DELETION_IN_PROGRESS');

export const createPostProxyScheduleGuard = ({
  postStore,
  platformPublishStore,
  socialConnectionStore,
  sync,
  readOwnerPlan,
  multiAccountEnabled = false,
  tikTokDirectPostEnabled = false,
  readAccountSetLimit,
  assertOwnerActive,
  runWithOwnerLifetime,
  isPaused = () => false,
  now = () => new Date(),
  batchSize = 50
}: {
  postStore: Pick<PostStore, 'findManyOwned'>;
  platformPublishStore: PlatformPublishStore;
  socialConnectionStore: AccountReader;
  sync: Pick<PostProxyPostSync, 'failWaitingRows'>;
  // Missing (local mock plans from a request header) means no check, like
  // the publish-time checks before PostProxy.
  readOwnerPlan?: ReadOwnerPlan;
  multiAccountEnabled?: boolean;
  // TIKTOK_DIRECT_POST_ENABLED; missing means off (fail closed), so waiting
  // TikTok Direct Posts are stopped.
  tikTokDirectPostEnabled?: boolean;
  // Included plus bought extra sets (socialAccountSetLimit.ts); missing means
  // the plan's limit, as before.
  readAccountSetLimit?: ReadOwnerSocialAccountSetLimit;
  assertOwnerActive: (ownerId: string) => Promise<void>;
  runWithOwnerLifetime: RunWithActiveOwner;
  // Every PostProxy call is paused (see PostProxyPublishing.isPaused). A
  // pause of creates only (402) does not stop the guard.
  isPaused?: () => boolean;
  now?: () => Date;
  batchSize?: number;
}): PostProxyScheduleGuard => {
  const provider: ProviderPublishStore | undefined = platformPublishStore.provider;
  if (!provider) throw new Error('The PostProxy schedule guard requires a platform publish store with provider state');
  if (!postStore.findManyOwned) throw new Error('The PostProxy schedule guard requires owner-scoped post reads');
  const findManyOwned: NonNullable<PostStore['findManyOwned']> = (input) => postStore.findManyOwned!(input);
  const limit = Math.max(1, Math.floor(batchSize));
  let nextSweepAtMs = 0;
  let nextBatchAtMs = 0;
  let cursor: string | undefined;
  const ownerChecks = new Map<string, Promise<void>>();
  // Nothing to check without a plan reader while Direct Post is allowed.
  const hasChecks = () => readOwnerPlan !== undefined || !tikTokDirectPostEnabled;
  const tikTokDirectPostClosedMessage = readPublicPublishFailureMessage(createTikTokDirectPostDisabledError(), 'TIKTOK');

  // Reads the owner's connections and sets once per check.
  const cachedAccounts = (reader: AccountReader): AccountReader => {
    let connections: ReturnType<AccountReader['listConnections']> | undefined;
    let sets: ReturnType<AccountReader['listAccountSets']> | undefined;
    return {
      listConnections: (input) => (connections ??= reader.listConnections(input)),
      listAccountSets: (userId) => (sets ??= reader.listAccountSets(userId))
    };
  };

  const lockedPlatforms = async (post: QueuedPost, platforms: Platform[], accounts: AccountReader, accountLimit: number) => {
    const locked: Platform[] = [];
    for (const platform of platforms) {
      const accountId = post.platformTargets?.[platform]?.accountId;
      try {
        await findSocialAccountForTarget(accounts, {
          userId: post.userId, platform, accountLimit, ...(accountId ? { accountId } : {})
        });
      } catch (error) {
        if (error instanceof SocialAccountLockedError) locked.push(platform);
        else throw error;
      }
    }
    return locked;
  };

  // One read of the owner's waiting rows and one of their posts.
  const checkOwnerPosts = async (userId: string) => {
    if (!hasChecks()) return;
    const rows = (await provider.listOwnerWaitingRows({ userId })).filter((row) => row.userId === userId);
    if (rows.length === 0) return;
    const posts = await findManyOwned({ userId, postIds: [...new Set(rows.map((row) => row.postId))] });
    const accounts = cachedAccounts(socialConnectionStore);
    // The plan and the set limit are read once, and only when a post still
    // needs the plan checks after the TikTok switch-off pass, so a failed
    // plan read cannot keep a switched-off Direct Post waiting.
    let planChecks: Promise<{ plan: SubscriptionPlan; accountLimit: number } | undefined> | undefined;
    const readPlanChecks = () => (planChecks ??= (async () => {
      if (!readOwnerPlan) return undefined;
      const plan = await readOwnerPlan(userId);
      const accountLimit = readAccountSetLimit
        ? await readAccountSetLimit(userId, plan)
        : multiAccountEnabled ? readSocialAccountSetLimit(plan, true) : 1;
      return { plan, accountLimit };
    })());
    // One post's failure does not stop the checks of the owner's other
    // posts; the first failure is reported after the loop.
    const failures: unknown[] = [];
    for (const post of posts) {
      if (post.userId !== userId || post.status !== 'QUEUED' || post.publishProvider !== 'POSTPROXY' ||
          post.scheduledAt === undefined) continue;
      const currentMs = now().getTime();
      const paused = isPaused();
      let platforms = post.platforms.filter((platform) => rows.some((row) =>
        row.postId === post.id && row.platform === platform && row.status === 'PENDING' &&
        (!row.providerPostId || (!paused && readPostProxyRowDueMs(row, post) > currentMs))));
      try {
        if (!tikTokDirectPostEnabled && platforms.includes('TIKTOK') &&
            readPlatformSettingsForPublish({ platform: 'TIKTOK', platformSettings: post.platformSettings })
              .TIKTOK?.publishMode === 'DIRECT_POST') {
          await sync.failWaitingRows({
            post, platforms: ['TIKTOK'], errorMessage: tikTokDirectPostClosedMessage,
            lastError: 'cancelled: TikTok Direct Post was switched off', onProviderFailure: 'throw',
            refundable: true
          });
          platforms = platforms.filter((platform) => platform !== 'TIKTOK');
        }
        if (platforms.length === 0) continue;
        const checks = await readPlanChecks();
        if (!checks) continue;
        if (!canSchedulePosts(checks.plan)) {
          await sync.failWaitingRows({
            post, platforms, errorMessage: paidPlanRequiredPublishError,
            lastError: 'cancelled: the paid plan ended before the post time', onProviderFailure: 'throw',
            refundable: true
          });
          continue;
        }
        const locked = await lockedPlatforms(post, platforms, accounts, checks.accountLimit);
        if (locked.length === 0) continue;
        await sync.failWaitingRows({
          post, platforms: locked, errorMessage: socialAccountLockedPublishError,
          lastError: 'cancelled: the account set is locked by the plan limit', onProviderFailure: 'throw',
          refundable: true
        });
      } catch (error) {
        failures.push(error);
      }
    }
    if (failures.length > 0) throw failures[0];
  };

  // One owner inside its lifetime; an owner being deleted is skipped (its
  // posts go with the account).
  const runOwner = async (userId: string) => {
    try {
      await runWithOwnerLifetime(userId, async () => {
        try {
          await assertOwnerActive(userId);
        } catch (error) {
          if (isOwnerUnavailableError(error)) return;
          throw error;
        }
        await checkOwnerPosts(userId);
      });
    } catch (error) {
      if (!isOwnerUnavailableError(error)) reportMonitoringError(error, { operation: 'postproxy.scheduleGuard' });
    }
  };

  const checkOwner = (userId: string) => {
    const previous = ownerChecks.get(userId) ?? Promise.resolve();
    const current = previous.then(() => runOwner(userId));
    ownerChecks.set(userId, current);
    void current.then(() => {
      if (ownerChecks.get(userId) === current) ownerChecks.delete(userId);
    });
    return current;
  };

  const sweepOnce = async () => {
    if (!hasChecks()) return;
    const currentMs = now().getTime();
    const owners = await provider.listGuardOwners({
      now: new Date(currentMs).toISOString(),
      dueBefore: new Date(currentMs + postProxyScheduleGuardWindowMs).toISOString(),
      limit,
      ...(cursor !== undefined ? { afterUserId: cursor } : {})
    });
    // A short batch ends the cycle; the next sweep starts from the first owner.
    cursor = owners.length >= limit ? owners.at(-1) : undefined;
    for (const userId of owners) await checkOwner(userId);
  };

  return {
    runIfDue: async () => {
      const currentMs = now().getTime();
      if (currentMs < nextBatchAtMs) return;
      // A cycle still in progress continues; otherwise a new one starts
      // only when the interval since the last start has passed.
      if (cursor === undefined) {
        if (currentMs < nextSweepAtMs) return;
        nextSweepAtMs = currentMs + postProxyScheduleGuardIntervalMs;
      }
      nextBatchAtMs = currentMs + postProxyScheduleGuardBatchPauseMs;
      await sweepOnce();
    },
    sweepOnce,
    checkOwner
  };
};
