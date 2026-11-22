import type { PlatformPublishStore, ProviderPublishStore } from '../platformPublishes/platformPublishStore.js';
import { readEffectivePlatformCaption } from '../posts/platformSettings.js';
import type { Platform, QueuedPost } from '../posts/postStore.js';
import { readPlatformSettingsForPublish } from '../../workers/platformDeliveryOutcome.js';
import type { PostProxyClient } from './postProxyClient.js';
import { postProxyResultCheckDelayMs } from './postProxyPublishing.js';

/**
 * Keeps PostProxy's copy of a waiting post in step with local edits
 * (SOCIAL_PUBLISHER=postproxy). Routes call these before changing the local
 * row; a PostProxy failure throws so the route can refuse the change.
 *
 * Rows PostProxy has not accepted yet need nothing here: the outbox reads
 * the post again when it sends them.
 *
 * Not wired into routes yet (caption edit, reschedule, publish now, cancel,
 * disconnect and plan-end sweepers come with the next change). PostProxy
 * accepts PATCH only until 5 minutes before the post's time; callers check
 * their own edit window first.
 */
export type PostProxyPostSync = {
  // Deletes the platform's post at PostProxy (when it was accepted; never on
  // the social platform) and its waiting row. 'not_waiting' when the row is
  // missing or already final, so nothing changed.
  cancelPlatformPublish: (input: { postId: string; platform: Platform }) => Promise<'cancelled' | 'not_waiting'>;
  // Sends the current caption and schedule of a waiting post to every
  // accepted platform row, and moves its result check to the new time.
  updateScheduledPosts: (input: { post: QueuedPost }) => Promise<void>;
};

export const createPostProxyPostSync = ({
  client,
  platformPublishStore,
  now = () => new Date()
}: {
  client: Pick<PostProxyClient, 'deletePost' | 'updatePost'>;
  platformPublishStore: PlatformPublishStore;
  now?: () => Date;
}): PostProxyPostSync => {
  const provider: ProviderPublishStore | undefined = platformPublishStore.provider;
  if (!provider) throw new Error('PostProxy post sync requires a platform publish store with provider state');

  return {
    cancelPlatformPublish: async ({ postId, platform }) => {
      const row = (await provider.listForPost(postId)).find((candidate) => candidate.platform === platform);
      if (!row || row.status !== 'PENDING') return 'not_waiting';
      // 'not_found' is fine: PostProxy no longer has it.
      if (row.providerPostId) await client.deletePost(row.providerPostId);
      // A row the outbox accepted meanwhile is not removed here; the outbox
      // deletes a post it could not record (see sendRow).
      return await provider.deletePending({
        postId, platform, expectedProviderPostId: row.providerPostId ?? null
      }) ? 'cancelled' : 'not_waiting';
    },
    updateScheduledPosts: async ({ post }) => {
      const rows = (await provider.listForPost(post.id)).filter((row) =>
        row.status === 'PENDING' && row.providerPostId && post.platforms.includes(row.platform));
      for (const row of rows) {
        const settings = readPlatformSettingsForPublish({ platform: row.platform, platformSettings: post.platformSettings });
        await client.updatePost(row.providerPostId!, {
          body: readEffectivePlatformCaption(post.caption, row.platform, settings) ?? '',
          ...(post.scheduledAt ? { scheduledAt: post.scheduledAt } : {})
        });
        const dueMs = Math.max(Date.parse(post.scheduledAt ?? now().toISOString()), now().getTime());
        await provider.scheduleResultCheck({
          postId: post.id, platform: row.platform, providerPostId: row.providerPostId!,
          nextCheckAt: new Date(dueMs + postProxyResultCheckDelayMs).toISOString()
        });
      }
    }
  };
};
