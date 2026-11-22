import { readPlatformVideoS3Key, type Platform, type QueuedPost } from '../posts/postStore.js';
import { isExplicitYoutubeSettings, type PlatformSettings } from '../posts/platformSettings.js';
import { createTikTokDirectPostDisabledError } from '../posts/tikTokDirectSettings.js';
import { SocialAccountReconnectRequiredError } from '../socialConnections/socialConnectionStore.js';
import { deriveYoutubeTitle } from '../../workers/postPeerPublisher.js';
import type { PostProxyPlatform } from './postProxyClient.js';

/**
 * Maps one PostDee platform row to PostProxy's per-platform parameters
 * (reference pages under https://postproxy.dev/reference/platforms/, read
 * 2026-11-22). Each platform row becomes its own PostProxy post with one
 * profile, so each `platforms` object holds exactly one platform.
 */

export const postProxyPlatformByPlatform: Record<Platform, PostProxyPlatform> = {
  TIKTOK: 'tiktok',
  YOUTUBE_SHORTS: 'youtube',
  INSTAGRAM_REELS: 'instagram',
  FACEBOOK_REELS: 'facebook'
};

// The video file a platform row sends: the platform's own processed file
// (Post.platformVideoS3Keys) when there is one, else the shared video.
export const resolvePlatformVideoKey = (
  post: Pick<QueuedPost, 'videoS3Key' | 'platformVideoS3Keys'>,
  platform: Platform
): string => readPlatformVideoS3Key(post, platform) ?? post.videoS3Key;

// Stable across retries of one row, so a retried create after a timeout
// replays PostProxy's first answer instead of creating a second post.
// PostProxy keeps keys for 24 hours; keys are at most 255 characters.
export const buildPostProxyIdempotencyKey = ({ postId, platform, generation }: {
  postId: string; platform: Platform; generation: number;
}) => `pd:${postId}:${platform}:g${generation}`;

export const buildPostProxyPlatformParameters = ({
  platform,
  caption,
  settings,
  coverUrl,
  coverFrameTimeMs,
  facebookPageId
}: {
  platform: Platform;
  caption: string;
  // The platform's normalized settings (readPlatformSettingsForPublish).
  settings: PlatformSettings;
  // Signed cover image URL (Instagram only).
  coverUrl?: string;
  coverFrameTimeMs?: number;
  // The chosen Facebook Page (SocialConnection.providerPlacementId).
  facebookPageId?: string;
}): Record<string, unknown> => {
  if (platform === 'TIKTOK') {
    // Direct Post needs creator info PostProxy does not offer, so TikTok
    // always goes to the creator's inbox. PostProxy ignores every other
    // TikTok parameter for a video draft (caption, privacy, AI label).
    if (settings.TIKTOK?.publishMode !== 'INBOX_DRAFT') throw createTikTokDirectPostDisabledError();
    return { upload_as_draft: true };
  }

  if (platform === 'YOUTUBE_SHORTS') {
    const youtube = settings.YOUTUBE_SHORTS;
    if (!youtube) throw new Error('YouTube publish settings are required');
    return {
      title: youtube.title ?? deriveYoutubeTitle(caption),
      privacy_status: youtube.visibility,
      // Legacy private posts never collected these answers.
      ...(isExplicitYoutubeSettings(youtube)
        ? { made_for_kids: youtube.madeForKids, contains_synthetic_media: youtube.containsSyntheticMedia }
        : {})
    };
  }

  if (platform === 'INSTAGRAM_REELS') {
    const instagram = settings.INSTAGRAM_REELS;
    if (!instagram) throw new Error('Instagram publish settings are required');
    return {
      format: 'reel',
      share_to_feed: instagram.shareToFeed,
      ...(instagram.isAiGenerated !== undefined ? { made_with_ai: instagram.isAiGenerated } : {}),
      // PostProxy ignores thumb_offset (milliseconds, a string) when a cover is set.
      ...(coverUrl
        ? { cover_url: coverUrl }
        : coverFrameTimeMs !== undefined ? { thumb_offset: String(coverFrameTimeMs) } : {})
    };
  }

  const facebook = settings.FACEBOOK_REELS;
  if (!facebook) throw new Error('Facebook publish settings are required');
  // PostProxy publishes Facebook Reels at once; Page drafts are refused when
  // the post is created, so one here is stale data.
  if (facebook.publishMode !== 'PUBLISH') throw new Error('Facebook Page drafts are not available');
  if (!facebookPageId) throw new SocialAccountReconnectRequiredError();
  // Facebook Reels take no AI label or cover in PostProxy's parameters.
  return { format: 'reel', page_id: facebookPageId };
};
