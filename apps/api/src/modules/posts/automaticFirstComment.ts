import type { PlatformSettings } from './platformSettings.js';
import type { PostPublishProvider } from './postStore.js';

/**
 * Automatic first comment (2026-12-17): an Instagram professional or
 * Facebook Page Reel may carry a first comment, which only PostProxy posts
 * (platforms.instagram/facebook.first_comment, see postProxyPostMapping.ts).
 * POST /posts refuses such a post with FIRST_COMMENT_NOT_AVAILABLE before
 * anything is stored or counted when another provider would publish it
 * (SOCIAL_PUBLISHER=postpeer, or a member on the free plan's PostPeer path),
 * so the comment is never dropped silently. GET /social-connections tells
 * the app where it is available (`firstCommentEnabled`).
 */
export const automaticFirstCommentPlatforms = ['INSTAGRAM_REELS', 'FACEBOOK_REELS'] as const;

// Whether `platformSettings` holds an automatic first comment that the post's
// provider cannot post. Reminder first comments never count: the member
// pastes them by hand.
export const hasUnavailableFirstComment = (
  platformSettings: PlatformSettings,
  publishProvider: PostPublishProvider | undefined
): boolean =>
  publishProvider !== 'POSTPROXY' &&
  automaticFirstCommentPlatforms.some((platform) => platformSettings[platform]?.firstComment !== undefined);
