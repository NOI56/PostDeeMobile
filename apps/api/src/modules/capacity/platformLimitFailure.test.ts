import { describe, expect, it } from 'vitest';
import { postProxyYouTubeUploadLimitMessage } from '../postProxy/postProxyPublishing.js';
import { isPlatformLimitFailure } from './platformLimitFailure.js';

describe('platform limit failure matcher', () => {
  it.each([
    // The member-facing YouTube limit message and YouTube's own reasons.
    ['YOUTUBE_SHORTS', postProxyYouTubeUploadLimitMessage, null],
    ['YOUTUBE_SHORTS', null, 'platform | quotaExceeded: The request cannot be completed because you have exceeded your quota.'],
    ['YOUTUBE_SHORTS', null, 'platform | The user has exceeded the number of videos they may upload.'],
    // Stored provider details: HTTP 429 kinds, TikTok's short codes, plain words.
    ['TIKTOK', null, 'rate_limited 429 | Too many requests'],
    ['TIKTOK', null, 'tiktok rate_limited spam_risk_too_many_posts 429'],
    ['TIKTOK', null, 'tiktok validation spam_risk_too_many_posts'],
    ['INSTAGRAM_REELS', null, 'platform | Application request limit reached'],
    ['FACEBOOK_REELS', null, 'platform | (#32) Page request limit reached'],
    ['THREADS', null, 'platform | You have reached the posting limit. Limit was reached for this account'],
    ['INSTAGRAM_REELS', null, 'platform | The daily posting limit has been exceeded'],
    ['FACEBOOK_REELS', null, 'unavailable 429'],
    ['THREADS', null, 'platform | Rate limit exceeded'],
    ['TIKTOK', null, 'Quota for this creator used up']
  ] as const)('recognises a limit on %s', (platform, errorMessage, providerLastError) => {
    expect(isPlatformLimitFailure({ platform, errorMessage, providerLastError })).toBe(true);
  });

  it.each([
    ['TIKTOK', 'TikTok did not accept this post. Check the TikTok account and the video before trying again.', 'platform | spam_risk_user_banned_from_posting'],
    ['YOUTUBE_SHORTS', 'YouTube did not accept this post. Check the YouTube channel and the video before trying again.', 'platform | invalid video'],
    ['INSTAGRAM_REELS', 'Publishing to this platform failed. Please try again later.', null],
    ['FACEBOOK_REELS', 'Publishing result could not be confirmed. Check the platform before trying again.', 'timeout'],
    ['THREADS', 'Threads is not available yet', 'local: PlatformNotAvailableError: Threads is not available yet'],
    // A number that only contains 429 is not HTTP 429.
    ['TIKTOK', null, 'platform | post 14290 failed with code 4291'],
    ['TIKTOK', null, null]
  ] as const)('leaves other %s failures alone', (platform, errorMessage, providerLastError) => {
    expect(isPlatformLimitFailure({ platform, errorMessage, providerLastError })).toBe(false);
  });
});
