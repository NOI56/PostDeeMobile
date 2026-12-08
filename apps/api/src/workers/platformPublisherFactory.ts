import type { ServerConfig } from '../config/env.js';
import { buildPlatformTarget } from '../modules/posts/platformTargets.js';
import {
  assertPostPeerPublishableAccount,
  findSocialAccountForTarget
} from '../modules/socialConnections/socialAccountTargets.js';
import {
  isPublishableSocialPlatform,
  type SocialConnectionStore
} from '../modules/socialConnections/socialConnectionStore.js';
import { readSocialAccountSetLimit } from '../modules/subscriptions/subscriptionEntitlements.js';
import type { ReadOwnerPlan } from './scheduledPublishPlan.js';
import type { ReadOwnerSocialAccountSetLimit } from '../modules/subscriptions/socialAccountSetLimit.js';
import type { DownloadAccessOptions, VideoStorage } from '../modules/storage/videoStorage.js';
import { createPostPeerTikTokClient } from '../modules/socialConnections/postPeerTikTokClient.js';
import { createPostPeerPublisher } from './postPeerPublisher.js';
import {
  type PlatformPublisher,
  createDisabledPlatformPublisher,
  createMockPlatformPublisher
} from './publishWorker.js';

// Signed download URLs (valid at least an hour, longer when `options` asks)
// for the provider to fetch the media. Shared by PostPeer and PostProxy
// publishing.
export const createSignedVideoUrlResolver =
  (videoStorage: VideoStorage) => async (videoS3Key: string, options?: DownloadAccessOptions) => {
    const access = await videoStorage.createDownloadAccess(videoS3Key, options);

    if (access.accessType !== 'signed-url' || !access.downloadUrl) {
      throw new Error('Signed video download access is required for social publishing');
    }

    return access.downloadUrl;
  };

/**
 * Selects the social publisher from config. Default is the mock publisher;
 * set SOCIAL_PUBLISHER=postpeer with a POSTPEER_API_KEY to publish for real.
 */
export const createPlatformPublisherFromConfig = ({
  config,
  videoStorage,
  socialConnectionStore,
  assertOwnerActive,
  readOwnerPlan,
  readAccountSetLimit
}: {
  config: ServerConfig;
  videoStorage?: VideoStorage;
  socialConnectionStore?: SocialConnectionStore;
  assertOwnerActive?: (userId: string) => Promise<void>;
  // Re-reads the owner's plan at publish time so an account over the plan's
  // limit is not used. Missing (local mock plans) means no lock check.
  readOwnerPlan?: ReadOwnerPlan;
  // Included plus bought extra sets (socialAccountSetLimit.ts); missing means
  // the plan's limit, as before.
  readAccountSetLimit?: ReadOwnerSocialAccountSetLimit;
}): PlatformPublisher => {
  // postproxy: posts are handed to PostProxy by its outbox
  // (modules/postProxy/postProxyPublishing.ts), never by this publisher.
  // With the free plan on PostPeer (SOCIAL_FREE_PLAN_PUBLISHER=postpeer) the
  // free members' PostPeer posts come here, as in postpeer mode.
  const freePlanOnPostPeer = config.socialPublisher === 'postproxy' && config.socialFreePlanPublisher === 'postpeer';
  if (config.socialPublisher === 'disabled' || (config.socialPublisher === 'postproxy' && !freePlanOnPostPeer)) {
    return createDisabledPlatformPublisher();
  }

  if (config.socialPublisher === 'postpeer' || freePlanOnPostPeer) {
    if (!config.postPeerApiKey) {
      throw new Error('POSTPEER_API_KEY is required when SOCIAL_PUBLISHER is postpeer');
    }

    if (!videoStorage) {
      throw new Error('VideoStorage is required when SOCIAL_PUBLISHER is postpeer');
    }

    return createPostPeerPublisher({
      apiKey: config.postPeerApiKey,
      baseUrl: config.postPeerApiBaseUrl,
      assertOwnerActive,
      tikTokDirectPostEnabled: config.tikTokDirectPostEnabled,
      tikTokClient: createPostPeerTikTokClient({
        apiKey: config.postPeerApiKey,
        baseUrl: config.postPeerApiBaseUrl
      }),
      accountIds: {
        TIKTOK: config.postPeerTiktokAccountId,
        YOUTUBE_SHORTS: config.postPeerYoutubeAccountId,
        INSTAGRAM_REELS: config.postPeerInstagramAccountId,
        FACEBOOK_REELS: config.postPeerFacebookAccountId
      },
      // A PostProxy account (kept after a rollback) needs a reconnect.
      resolveAccountId: socialConnectionStore
        ? async ({ userId, platform }) =>
            isPublishableSocialPlatform(platform)
              ? assertPostPeerPublishableAccount(await socialConnectionStore.getConnection({ userId, platform }))
                ?.postPeerAccountId
              : undefined
        : undefined,
      resolveCurrentPlatformTarget: socialConnectionStore
        ? async ({ userId, platform, accountId }) => {
            if (!isPublishableSocialPlatform(platform)) {
              return undefined;
            }
            // The account the post is bound to (in any account set); an
            // account whose set is locked throws SocialAccountLockedError.
            const accountLimit = readOwnerPlan && readAccountSetLimit
              ? await readAccountSetLimit(userId, await readOwnerPlan(userId))
              : readOwnerPlan && config.socialMultiAccountEnabled === true
                ? readSocialAccountSetLimit(await readOwnerPlan(userId), true)
                : readOwnerPlan ? 1 : undefined;
            const connection = assertPostPeerPublishableAccount(await findSocialAccountForTarget(socialConnectionStore, {
              userId,
              platform,
              ...(accountId ? { accountId } : {}),
              ...(accountLimit !== undefined ? { accountLimit } : {})
            }));
            return connection ? buildPlatformTarget(connection) : undefined;
          }
        : undefined,
      resolveVideoUrl: createSignedVideoUrlResolver(videoStorage)
    });
  }

  return createMockPlatformPublisher();
};
