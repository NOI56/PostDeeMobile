// Whether a failed platform delivery failed because a limit was reached
// (quota, rate limit, "limit reached", "too many", HTTP 429) rather than
// because of the video or the account. Used by the capacity alert
// "limitFailure:<platform>". Reads the stored public message (errorMessage,
// a fixed text) and the sanitized provider detail (providerLastError, error
// kinds such as "rate_limited 429" and short codes such as TikTok's
// spam_risk_too_many_posts); never shown to members.
import type { Platform } from '../posts/postStore.js';
import { youTubeUploadLimitPattern } from '../postProxy/postProxyPublishing.js';

const genericLimitPattern =
  /quota|rate[\s_-]?limit|limit[\s_-]*(?:was[\s_-]+|has[\s_-]+been[\s_-]+)?(?:reached|exceeded)|too[\s_-]?many|(?<!\d)429(?!\d)/i;

export type PlatformFailureDetail = {
  platform: Platform;
  errorMessage: string | null;
  providerLastError: string | null;
};

/** YouTube's existing matcher applies to every platform, plus the generic limit words. */
export const isPlatformLimitFailure = ({ errorMessage, providerLastError }: PlatformFailureDetail): boolean =>
  [errorMessage, providerLastError].some(detail =>
    typeof detail === 'string' && (youTubeUploadLimitPattern.test(detail) || genericLimitPattern.test(detail)));
