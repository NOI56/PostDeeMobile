import type { PostProxyPostSync } from '../postProxy/postProxyPostSync.js';
import type { PublishQueue } from '../queue/publishQueue.js';
import { readPublicPublishFailureMessage } from '../../workers/publishWorker.js';
import type { Platform, PostStore } from './postStore.js';

export type PendingPlatformPostCancelResult = {
  removedPosts: number;
  trimmedPosts: number;
  // mode 'fail': PostProxy platforms marked FAILED.
  failedPlatforms?: number;
};

export type CancelPendingPlatformPosts = (input: {
  userId: string;
  platform: Platform;
  // The provider account that left. Posts bound to another account of the
  // same platform are kept. Without it every pending post of the platform.
  accountId?: string;
  // With accountId: posts bound to a different platform account under the
  // same provider id are kept too (a slot re-authorized to another account).
  externalAccountId?: string;
  // 'remove' (default, transfer): the post or platform is removed as
  // `DELETE /posts/:id` would. 'fail' (disconnect, reconnect to another
  // account): only PostProxy posts change; their waiting platforms are
  // cancelled at PostProxy and become FAILED with today's publish-time
  // message for an account that left, and their units are returned. Other
  // posts keep today's publish-time check.
  mode?: 'remove' | 'fail';
}) => Promise<PendingPlatformPostCancelResult>;

/**
 * Cancels one member's not-yet-sent posts for a platform after that platform's
 * account left their PostDee account. A post scheduled only to that platform
 * is removed the same way `DELETE /posts/:id` removes it; a post with other
 * platforms keeps them and its schedule. Posts already publishing or finished
 * are never touched, and nothing of another member is read.
 *
 * PostProxy posts (publishProvider POSTPROXY) are cancelled at PostProxy
 * first. The account's PostProxy profile is already gone in every caller
 * (deleted, moved or replaced), so PostProxy can no longer publish them and a
 * PostProxy failure does not stop the local cancel; the failed delete is
 * owed and retried until PostProxy confirms (postProxyPendingDeleteStore).
 */
export const createPendingPlatformPostCanceller = ({
  postStore,
  publishQueue,
  postProxyPostSync
}: {
  postStore: Pick<PostStore, 'list' | 'remove' | 'removePlatform'>;
  publishQueue: Pick<PublishQueue, 'remove'>;
  postProxyPostSync?: PostProxyPostSync;
}): CancelPendingPlatformPosts => async ({ userId, platform, accountId, externalAccountId, mode = 'remove' }) => {
  const result: PendingPlatformPostCancelResult = { removedPosts: 0, trimmedPosts: 0 };
  const posts = await postStore.list({ userId });

  for (const post of posts) {
    if (post.userId !== userId || post.status !== 'QUEUED' || !post.platforms.includes(platform)) {
      continue;
    }

    const boundTarget = post.platformTargets?.[platform];
    if (accountId !== undefined && boundTarget !== undefined && boundTarget.accountId !== accountId) {
      continue;
    }
    if (accountId !== undefined && externalAccountId !== undefined && boundTarget?.externalAccountId !== undefined &&
        boundTarget.externalAccountId !== externalAccountId) {
      continue;
    }

    const sync = post.publishProvider === 'POSTPROXY' ? postProxyPostSync : undefined;
    if (mode === 'fail') {
      if (!sync) continue;
      // Never sent, so the platform's unit goes back.
      const failed = await sync.failWaitingRows({
        post, platforms: [platform],
        errorMessage: readPublicPublishFailureMessage(new Error('The connected account left'), platform),
        lastError: 'cancelled: the connected account left before the post time',
        onProviderFailure: 'continue',
        refundable: true
      });
      result.failedPlatforms = (result.failedPlatforms ?? 0) + failed;
      continue;
    }

    if (post.platforms.length === 1) {
      // The store removes only a still-queued post, so a post the scheduler
      // claimed meanwhile is left alone.
      const remove = () => postStore.remove({ postId: post.id, userId });
      if (sync ? await sync.cancelPost({ post, remove, onProviderFailure: 'continue' }) : await remove()) {
        await publishQueue.remove(post.id);
        result.removedPosts += 1;
      }
      continue;
    }

    if (!postStore.removePlatform) continue;
    const removePlatform = () => postStore.removePlatform!({ postId: post.id, userId, platform });
    if (sync
      ? await sync.removePlatform({ post, platform, remove: removePlatform, onProviderFailure: 'continue' })
      : await removePlatform()) {
      result.trimmedPosts += 1;
    }
  }

  return result;
};
