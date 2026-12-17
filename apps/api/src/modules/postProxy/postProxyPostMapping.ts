import { readPlatformVideoS3Key, type Platform, type QueuedPost } from '../posts/postStore.js';
import { isExplicitYoutubeSettings, type PlatformSettings } from '../posts/platformSettings.js';
import {
  buildPostProxyTikTokCreatorInfo,
  createTikTokDirectPostDisabledError,
  isExplicitTikTokDirectSettings,
  validateTikTokDirectCaption,
  validateTikTokDirectSettings
} from '../posts/tikTokDirectSettings.js';
import { isValidThreadsTopicTag } from '../posts/threadsPlatform.js';
import { SocialAccountReconnectRequiredError } from '../socialConnections/socialConnectionStore.js';
import { deriveYoutubeTitle } from '../../workers/postPeerPublisher.js';
import type { AutomaticPlatform } from '../reminders/reminderChannels.js';
import type { PostProxyPlatform } from './postProxyClient.js';

/**
 * Maps one PostDee platform row to PostProxy's per-platform parameters
 * (reference pages under https://postproxy.dev/reference/platforms/, read
 * 2026-11-22). Each platform row becomes its own PostProxy post with one
 * profile, so each `platforms` object holds exactly one platform.
 */

// Reminder platforms (modules/reminders) have no entry: nothing sends them
// to PostProxy (reminder posts have publishProvider REMINDER).
export const postProxyPlatformByPlatform: Readonly<Partial<Record<Platform, PostProxyPlatform>>> = {
  TIKTOK: 'tiktok',
  YOUTUBE_SHORTS: 'youtube',
  INSTAGRAM_REELS: 'instagram',
  FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
} satisfies Record<AutomaticPlatform, PostProxyPlatform>;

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

// Automatic first comment (2026-12-17, automaticFirstComment.ts): PostProxy
// posts it under an Instagram or Facebook Reel and a Threads post right
// after publishing, under a YouTube Short once YouTube has processed it, and
// under a TikTok Direct Post once TikTok's moderation made it public (max
// 2,196 characters on Instagram, 150 on TikTok, 500 on Threads). No webhook
// reports a comment that failed, so PostDee checks it itself once the row is
// published (postProxyFirstCommentChecks.ts). A caption edit or a new time sends no
// platform parameters except YouTube's, which leave it out
// (postProxyPostSync.ts), and PostProxy merges update parameters, so it
// keeps it; publish now creates the post again from the stored settings.
// TikTok takes it only from profiles connected on or after 2026-09-30
// (others answer 422); every PostDee PostProxy TikTok profile is newer,
// because PostDee moved to PostProxy in late 2026-11.
const readFirstCommentParameter = (firstComment: string | undefined) =>
  firstComment !== undefined ? { first_comment: firstComment } : {};

export const buildPostProxyPlatformParameters = ({
  platform,
  caption,
  settings,
  coverUrl,
  coverFrameTimeMs,
  facebookPageId,
  tikTokDirectPostEnabled = false,
  tikTokPrivateOnly = false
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
  // TIKTOK_DIRECT_POST_ENABLED; missing means off (fail closed).
  tikTokDirectPostEnabled?: boolean;
  // POSTPROXY_TIKTOK_PRIVATE_ONLY: Direct Post must be Only me.
  tikTokPrivateOnly?: boolean;
}): Record<string, unknown> => {
  if (platform === 'TIKTOK') {
    const tikTok = settings.TIKTOK;
    // An inbox draft: PostProxy ignores every other TikTok parameter for a
    // video draft, the caption included (the creator writes it in TikTok),
    // and never adds a first comment to one.
    if (tikTok?.publishMode === 'INBOX_DRAFT') return { upload_as_draft: true };
    // Direct Post: only the member-chosen shape, only while the switch is
    // on. The private default of very old apps cannot be honoured (TikTok's
    // Business API publishes videos publicly) and is never turned into a draft.
    if (!isExplicitTikTokDirectSettings(tikTok) || !tikTokDirectPostEnabled) {
      throw createTikTokDirectPostDisabledError();
    }
    // The same fixed rules POST /posts checked: public only, 600 seconds.
    validateTikTokDirectCaption(caption);
    // Only me while POSTPROXY_TIKTOK_PRIVATE_ONLY is on.
    validateTikTokDirectSettings(buildPostProxyTikTokCreatorInfo(undefined, { privateOnly: tikTokPrivateOnly }), tikTok);
    // disable_* default to true at PostProxy, so each one is always sent.
    return {
      privacy_status: tikTok.privacyLevel,
      disable_comment: tikTok.disableComment,
      disable_duet: tikTok.disableDuet,
      disable_stitch: tikTok.disableStitch,
      made_with_ai: tikTok.isAigc,
      brand_content_toggle: tikTok.brandContentToggle,
      brand_organic_toggle: tikTok.brandOrganicToggle,
      // POST /posts takes it only with comments allowed (disable_comment false).
      ...readFirstCommentParameter(tikTok.firstComment)
    };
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
        : {}),
      // POST /posts takes it only for a video not made for kids (comments on).
      ...readFirstCommentParameter(youtube.firstComment)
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
        : coverFrameTimeMs !== undefined ? { thumb_offset: String(coverFrameTimeMs) } : {}),
      ...readFirstCommentParameter(instagram.firstComment)
    };
  }

  if (platform === 'THREADS') {
    const threads = settings.THREADS;
    if (!threads) throw new Error('Threads publish settings are required');
    // One optional topic tag without '#' (checked by POST /posts; PostProxy
    // answers 422 to periods and ampersands). No cover, AI label or draft.
    const topicTag = threads.topicTag;
    if (topicTag !== undefined && !isValidThreadsTopicTag(topicTag)) {
      throw new Error('The Threads topic is invalid');
    }
    return {
      ...(topicTag !== undefined ? { topic_tag: topicTag } : {}),
      ...readFirstCommentParameter(threads.firstComment)
    };
  }

  const facebook = settings.FACEBOOK_REELS;
  if (!facebook) throw new Error('Facebook publish settings are required');
  // PostProxy publishes Facebook Reels at once; Page drafts are refused when
  // the post is created, so one here is stale data.
  if (facebook.publishMode !== 'PUBLISH') throw new Error('Facebook Page drafts are not available');
  if (!facebookPageId) throw new SocialAccountReconnectRequiredError();
  // Facebook Reels take no AI label or cover in PostProxy's parameters.
  return { format: 'reel', page_id: facebookPageId, ...readFirstCommentParameter(facebook.firstComment) };
};
