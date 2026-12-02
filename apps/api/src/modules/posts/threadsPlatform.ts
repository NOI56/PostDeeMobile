import type { Platform } from './postStore.js';

/**
 * Threads as a fifth destination (plan docs/superpowers/plans/2026-12-01-threads.md).
 * Threads posts go only through PostProxy (SOCIAL_PUBLISHER=postproxy): PostPeer
 * has no Threads support, so every other publishing mode refuses the platform
 * with PLATFORM_NOT_AVAILABLE. Limits from PostProxy's Threads reference
 * (https://postproxy.dev/reference/platforms/threads/, read 2026-12-01).
 */

// Strict text limit of a Threads post.
export const threadsCaptionMaxLength = 500;

// One video per post, up to 5 minutes. The app trims to it (trim to fit);
// the API does not know a clip's length.
export const threadsMaxVideoDurationSeconds = 300;

// One topic tag per post, without the leading '#'.
export const threadsTopicTagMaxLength = 50;

export const platformNotAvailableResponse = {
  status: 'error',
  code: 'PLATFORM_NOT_AVAILABLE',
  message: 'Threads is not available yet'
} as const;

export const threadsTopicInvalidResponse = {
  status: 'error',
  code: 'THREADS_TOPIC_INVALID',
  message: `The Threads topic must have 1-${threadsTopicTagMaxLength} characters and cannot contain . or &`
} as const;

// Platforms only the PostProxy publisher can send.
const postProxyOnlyPlatforms: ReadonlySet<Platform> = new Set(['THREADS']);

export const isPlatformAvailableForPublisher = (platform: Platform, postProxy: boolean) =>
  postProxy || !postProxyOnlyPlatforms.has(platform);

// The first platform of the list the publishing mode cannot send, if any.
export const findUnavailablePlatform = (platforms: readonly Platform[], postProxy: boolean) =>
  platforms.find((platform) => !isPlatformAvailableForPublisher(platform, postProxy));

// Removes every leading '#' (and the spaces around them) and trims, like the
// app's cleanThreadsTopic, so '##topic' typed in any app build is 'topic'.
// Validity is checked separately, so a wrong topic is answered with
// THREADS_TOPIC_INVALID instead of a generic settings error.
export const normalizeThreadsTopicTag = (value: string) =>
  value.replace(/^[\s#]+/u, '').trim();

// A normalized topic: 1-50 characters (code points), not blank, without the
// periods and ampersands PostProxy refuses.
export const isValidThreadsTopicTag = (value: string) => {
  const length = [...value].length;
  return length >= 1 && length <= threadsTopicTagMaxLength && value.trim().length > 0 &&
    !/[.&]/.test(value);
};

export class PlatformNotAvailableError extends Error {
  readonly code = 'PLATFORM_NOT_AVAILABLE';
  readonly statusCode = 409;
  constructor(readonly platform: Platform) {
    super(platformNotAvailableResponse.message);
    this.name = 'PlatformNotAvailableError';
  }
}
