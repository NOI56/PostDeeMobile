import type { PlatformSettings } from './platformSettings.js';
import type { PostPublishProvider } from './postStore.js';

/**
 * Automatic first comment (2026-12-17): an Instagram professional or
 * Facebook Page Reel, and since round 3 a TikTok Direct Post, a YouTube
 * Short or a Threads post, may carry a first comment, which only PostProxy
 * posts (platforms.<platform>.first_comment, see postProxyPostMapping.ts).
 * POST /posts refuses such a post with FIRST_COMMENT_NOT_AVAILABLE before
 * anything is stored or counted when another provider would publish it
 * (SOCIAL_PUBLISHER=postpeer, or a member on the free plan's PostPeer path),
 * or when its TikTok row would go to PostDee's own TikTok runner
 * (TIKTOK_PUBLISHER=direct), so the comment is never dropped silently.
 * GET /social-connections tells the app where it is available
 * (`firstCommentEnabled`).
 */
export const automaticFirstCommentPlatforms = [
  'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'TIKTOK', 'YOUTUBE_SHORTS', 'THREADS'
] as const;

// Whether `platformSettings` holds an automatic first comment that the post's
// provider cannot post. `tikTokDirectDelivery`: the TikTok row goes to
// PostDee's own TikTok runner, which posts no comment. Reminder first
// comments never count: the member pastes them by hand.
export const hasUnavailableFirstComment = (
  platformSettings: PlatformSettings,
  publishProvider: PostPublishProvider | undefined,
  tikTokDirectDelivery = false
): boolean =>
  (publishProvider !== 'POSTPROXY' &&
    automaticFirstCommentPlatforms.some((platform) => platformSettings[platform]?.firstComment !== undefined)) ||
  (tikTokDirectDelivery && platformSettings.TIKTOK?.firstComment !== undefined);
