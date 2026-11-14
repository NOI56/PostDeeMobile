import type { PublishQueue } from '../queue/publishQueue.js';
import type { Platform, PostStore } from './postStore.js';

export type PendingPlatformPostCancelResult = {
  removedPosts: number;
  trimmedPosts: number;
};

export type CancelPendingPlatformPosts = (input: {
  userId: string;
  platform: Platform;
  // The provider account that left. Posts bound to another account of the
  // same platform are kept. Without it every pending post of the platform.
  accountId?: string;
}) => Promise<PendingPlatformPostCancelResult>;

/**
 * Cancels one member's not-yet-sent posts for a platform after that platform's
 * account left their PostDee account. A post scheduled only to that platform
 * is removed the same way `DELETE /posts/:id` removes it; a post with other
 * platforms keeps them and its schedule. Posts already publishing or finished
 * are never touched, and nothing of another member is read.
 */
export const createPendingPlatformPostCanceller = ({
  postStore,
  publishQueue
}: {
  postStore: Pick<PostStore, 'list' | 'remove' | 'removePlatform'>;
  publishQueue: Pick<PublishQueue, 'remove'>;
}): CancelPendingPlatformPosts => async ({ userId, platform, accountId }) => {
  const result: PendingPlatformPostCancelResult = { removedPosts: 0, trimmedPosts: 0 };
  const posts = await postStore.list({ userId });

  for (const post of posts) {
    if (post.userId !== userId || post.status !== 'QUEUED' || !post.platforms.includes(platform)) {
      continue;
    }

    const boundAccountId = post.platformTargets?.[platform]?.accountId;
    if (accountId !== undefined && boundAccountId !== undefined && boundAccountId !== accountId) {
      continue;
    }

    if (post.platforms.length === 1) {
      // The store removes only a still-queued post, so a post the scheduler
      // claimed meanwhile is left alone.
      if (await postStore.remove({ postId: post.id, userId })) {
        await publishQueue.remove(post.id);
        result.removedPosts += 1;
      }
      continue;
    }

    if (postStore.removePlatform && await postStore.removePlatform({ postId: post.id, userId, platform })) {
      result.trimmedPosts += 1;
    }
  }

  return result;
};
