import type { Platform, PostStore } from '../modules/posts/postStore.js';
import { reportMonitoringError } from '../monitoring/sentryMonitoring.js';

/**
 * Returns the post units of platforms the in-process publisher (PostPeer,
 * which the free plan uses) never published: a failure the provider or
 * PostDee reported for sure, or a post failed before any provider call (owner
 * rule 2026-12-06: a credit is spent only on a post that went out). An
 * unknown outcome never comes here, since it may have been published.
 *
 * Uses the same once-per-platform store step as PostProxy publishing
 * (refundProviderPlatform): an add-on unit goes back first, the platform
 * result then reads `refunded: true`, and a later cancel or platform removal
 * never returns the unit again. Best effort: the post's result and push are
 * already decided, so a failure here is only reported.
 */
export const returnUnsentPostUnits = async ({
  postStore,
  postId,
  userId,
  platforms
}: {
  postStore: Pick<PostStore, 'refundProviderPlatform'>;
  postId: string;
  userId: string | undefined;
  platforms: readonly Platform[] | undefined;
}) => {
  if (!userId || !postStore.refundProviderPlatform || !platforms?.length) return;
  for (const platform of new Set(platforms)) {
    try {
      await postStore.refundProviderPlatform({ postId, userId, platform });
    } catch (error) {
      reportMonitoringError(error, { operation: 'publishing.refund', platform });
    }
  }
};
