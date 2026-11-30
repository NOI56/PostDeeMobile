import { createHash } from 'node:crypto';

import { TikTokPublishingError, type TikTokCreatorInfo } from '../socialConnections/postPeerTikTokClient.js';
import type { TikTokDirectPostSettings, TikTokPlatformSettings } from './platformSettings.js';
import { normalizePersistedPlatformTargets, type PlatformTarget } from './platformTargets.js';

export type { TikTokDirectPostSettings } from './platformSettings.js';
export const validateTikTokDirectCaption = (caption: string | undefined): void => {
  // TikTok's title limit counts UTF-16 units, matching JavaScript string length.
  if ((caption?.length ?? 0) > 2200) throw new TikTokPublishingError(
    'TIKTOK_CAPTION_TOO_LONG', 400,
    'TikTok captions must not exceed 2200 UTF-16 characters. Shorten the caption before posting.'
  );
};
export const buildTikTokConnectionRevision = ({ userId, target }: {
  userId: string;
  target: PlatformTarget;
}): string => {
  const normalized = normalizePersistedPlatformTargets({ TIKTOK: target }, ['TIKTOK'])?.TIKTOK;
  if (!userId.trim() || !normalized) throw new Error('TikTok connection is required');
  return createHash('sha256').update(JSON.stringify([
    userId.trim(), normalized.accountId, normalized.connectedAt, normalized.externalAccountId ?? null
  ])).digest('hex');
};
/**
 * Member-chosen Direct Post is offered only while TIKTOK_DIRECT_POST_ENABLED is
 * on (off until the publishing provider's TikTok audit is approved). The API,
 * the publishing-options route and the worker all refuse with this error.
 */
export const tikTokDirectPostDisabledMessage =
  'TikTok Direct Post is not available. Send the video to TikTok as a draft instead.';
export const createTikTokDirectPostDisabledError = (): TikTokPublishingError =>
  new TikTokPublishingError('TIKTOK_DIRECT_POST_DISABLED', 403, tikTokDirectPostDisabledMessage);

/**
 * SOCIAL_PUBLISHER=postproxy: PostProxy has no TikTok creator-info lookup.
 * Its TikTok accounts post through TikTok's Business API, which publishes
 * every Direct Post video publicly (live test 2026-11-23), so the options
 * are fixed: public only, every interaction may be allowed, and the app's
 * own 600-second TikTok limit. The name comes from the saved connection;
 * there is no avatar.
 *
 * `privateOnly` (POSTPROXY_TIKTOK_PRIVATE_ONLY): PostDee's own TikTok app is
 * saved at PostProxy but not audited by TikTok yet, so TikTok accepts only
 * Only me (SELF_ONLY); that is then the only option.
 */
export const postProxyTikTokMaxVideoDurationSec = 600;
export const buildPostProxyTikTokCreatorInfo = (
  displayName: string | undefined,
  { privateOnly = false }: { privateOnly?: boolean } = {}
): TikTokCreatorInfo => {
  const name = displayName?.trim() || 'TikTok';
  return {
    creatorAvatarUrl: '',
    creatorUsername: name,
    creatorNickname: name,
    privacyLevelOptions: [privateOnly ? 'SELF_ONLY' : 'PUBLIC_TO_EVERYONE'],
    commentDisabled: false,
    duetDisabled: false,
    stitchDisabled: false,
    maxVideoPostDurationSec: postProxyTikTokMaxVideoDurationSec
  };
};

export const isExplicitTikTokDirectSettings = (
  settings: TikTokPlatformSettings | undefined
): settings is TikTokDirectPostSettings =>
  settings?.publishMode === 'DIRECT_POST' && 'musicUsageConfirmed' in settings;

export const validateTikTokDirectSettings = (
  info: TikTokCreatorInfo,
  settings: TikTokDirectPostSettings
): void => {
  if (
    !info.privacyLevelOptions.includes(settings.privacyLevel) ||
    (info.commentDisabled && !settings.disableComment) ||
    (info.duetDisabled && !settings.disableDuet) ||
    (info.stitchDisabled && !settings.disableStitch) ||
    !Number.isFinite(settings.videoDurationSeconds) || settings.videoDurationSeconds <= 0 ||
    settings.videoDurationSeconds > Math.min(info.maxVideoPostDurationSec, 600) ||
    settings.musicUsageConfirmed !== true ||
    (settings.brandContentToggle &&
      (!settings.brandedContentPolicyConfirmed || settings.privacyLevel === 'SELF_ONLY'))
  ) throw new TikTokPublishingError(
    'TIKTOK_DIRECT_SETTINGS_INVALID', 409,
    'TikTok publishing options changed or are unavailable. Review the post again.'
  );
};
