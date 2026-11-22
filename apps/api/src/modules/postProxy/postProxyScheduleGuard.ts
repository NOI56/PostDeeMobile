import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { PlatformPublishStore, ProviderPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { Platform, PostStore, QueuedPost } from '../posts/postStore.js';
import { findSocialAccountForTarget } from '../socialConnections/socialAccountTargets.js';
import { SocialAccountLockedError, type SocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { canSchedulePosts, readSocialAccountSetLimit } from '../subscriptions/subscriptionEntitlements.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { socialAccountLockedPublishError } from '../../workers/publishWorker.js';
import { paidPlanRequiredPublishError, type ReadOwnerPlan } from '../../workers/scheduledPublishPlan.js';
import type { PostProxyPostSync } from './postProxyPostSync.js';

/**
 * PostProxy holds the schedule, so the checks the in-process worker made when
 * a scheduled post came due run here instead (SOCIAL_PUBLISHER=postproxy):
 *
 * - The owner's plan no longer allows scheduling (canSchedulePosts, the same
 *   plan read as the old publish-time check): every waiting platform of the
 *   owner's future posts is deleted at PostProxy and fails with
 *   PAID_PLAN_REQUIRED. Units used at creation are not refunded, as before.
 * - The account set a waiting platform is bound to is locked by the plan's
 *   account-set limit: that platform fails with SOCIAL_ACCOUNT_LOCKED.
 *
 * Every 10 minutes for a bounded batch of owners (resuming after the last
 * owner checked), and at once for one owner after a RevenueCat subscription
 * event. One owner is checked at a time inside its owner lifetime; checks of
 * the same owner in this process run one after another. Failing a row is a
 * compare-and-set, so repeated runs change nothing. Posts set to publish now
 * and posts already due are left alone (they are going out).
 */
export const postProxyScheduleGuardIntervalMs = 10 * 60_000;

export type PostProxyScheduleGuard = {
  // The 10-minute sweep, when due (called on every scheduler poll).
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
  assertOwnerActive,
  runWithOwnerLifetime,
  isPaused = () => false,
  now = () => new Date(),
  batchSize = 50
}: {
  postStore: Pick<PostStore, 'list'>;
  platformPublishStore: PlatformPublishStore;
  socialConnectionStore: AccountReader;
  sync: Pick<PostProxyPostSync, 'failWaitingRows'>;
  // Missing (local mock plans from a request header) means no check, like
  // the publish-time checks before PostProxy.
  readOwnerPlan?: ReadOwnerPlan;
  multiAccountEnabled?: boolean;
  assertOwnerActive: (ownerId: string) => Promise<void>;
  runWithOwnerLifetime: RunWithActiveOwner;
  // PostProxy refused calls for a while (see PostProxyPublishing.isPaused).
  isPaused?: () => boolean;
  now?: () => Date;
  batchSize?: number;
}): PostProxyScheduleGuard => {
  const provider: ProviderPublishStore | undefined = platformPublishStore.provider;
  if (!provider) throw new Error('The PostProxy schedule guard requires a platform publish store with provider state');
  const limit = Math.max(1, Math.floor(batchSize));
  let nextSweepAtMs = 0;
  let cursor: string | undefined;
  const ownerChecks = new Map<string, Promise<void>>();

  // Reads the owner's connections and sets once per check.
  const cachedAccounts = (reader: AccountReader): AccountReader => {
    let connections: ReturnType<AccountReader['listConnections']> | undefined;
    let sets: ReturnType<AccountReader['listAccountSets']> | undefined;
    return {
      listConnections: (input) => (connections ??= reader.listConnections(input)),
      listAccountSets: (userId) => (sets ??= reader.listAccountSets(userId))
    };
  };

  const waitingPlatforms = async (post: QueuedPost) => {
    const rows = await provider.listForPost(post.id);
    return post.platforms.filter((platform) =>
      rows.some((row) => row.platform === platform && row.status === 'PENDING'));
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

  const checkOwnerPosts = async (userId: string) => {
    if (!readOwnerPlan || isPaused()) return;
    const plan = await readOwnerPlan(userId);
    const currentMs = now().getTime();
    const posts = (await postStore.list({ userId })).filter((post) =>
      post.userId === userId && post.status === 'QUEUED' && post.publishProvider === 'POSTPROXY' &&
      post.scheduledAt !== undefined && Date.parse(post.scheduledAt) > currentMs);
    const accounts = cachedAccounts(socialConnectionStore);
    const accountLimit = multiAccountEnabled ? readSocialAccountSetLimit(plan, true) : 1;
    for (const post of posts) {
      if (isPaused()) return;
      const platforms = await waitingPlatforms(post);
      if (platforms.length === 0) continue;
      if (!canSchedulePosts(plan)) {
        await sync.failWaitingRows({
          post, platforms, errorMessage: paidPlanRequiredPublishError,
          lastError: 'cancelled: the paid plan ended before the post time', onProviderFailure: 'throw'
        });
        continue;
      }
      const locked = await lockedPlatforms(post, platforms, accounts, accountLimit);
      if (locked.length === 0) continue;
      await sync.failWaitingRows({
        post, platforms: locked, errorMessage: socialAccountLockedPublishError,
        lastError: 'cancelled: the account set is locked by the plan limit', onProviderFailure: 'throw'
      });
    }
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
    if (!readOwnerPlan || isPaused()) return;
    const rows = await provider.listScheduledRows({
      now: now().toISOString(), limit, ...(cursor !== undefined ? { afterUserId: cursor } : {})
    });
    const owners = [...new Set(rows.map((row) => row.userId))];
    // A short batch ends the cycle; the next sweep starts from the first owner.
    cursor = rows.length >= limit ? owners.at(-1) : undefined;
    for (const userId of owners) {
      if (isPaused()) return;
      await checkOwner(userId);
    }
  };

  return {
    runIfDue: async () => {
      if (now().getTime() < nextSweepAtMs) return;
      nextSweepAtMs = now().getTime() + postProxyScheduleGuardIntervalMs;
      await sweepOnce();
    },
    sweepOnce,
    checkOwner
  };
};
