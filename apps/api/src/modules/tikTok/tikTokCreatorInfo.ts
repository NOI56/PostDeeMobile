import { TikTokPublishingError, type TikTokCreatorInfo } from '../socialConnections/postPeerTikTokClient.js';
import type { SocialConnection } from '../socialConnections/socialConnectionStore.js';
import { TikTokApiError, type TikTokClient } from './tikTokClient.js';
import { TikTokReconnectRequiredError, type TikTokTokenService } from './tikTokTokenService.js';

/**
 * TikTok's own creator info for a direct TikTok account
 * (TIKTOK_PUBLISHER=direct). One rule for the publishing-options route,
 * `POST /posts` and the TikTok runner right before it sends.
 *
 * While TIKTOK_APP_AUDITED is not true, TikTok accepts only private posts
 * from PostDee's app, so only SELF_ONLY is offered; when TikTok no longer
 * offers SELF_ONLY to the account, nothing is usable.
 */
export type DirectTikTokCreatorInfoReader = {
  tokens: Pick<TikTokTokenService, 'getAccessToken'>;
  client: Pick<TikTokClient, 'queryCreatorInfo'>;
  appAudited: boolean;
};

// Undefined: nothing the app may post with.
export const limitTikTokCreatorInfoToAudit = (
  info: TikTokCreatorInfo,
  appAudited: boolean
): TikTokCreatorInfo | undefined => {
  if (appAudited) return info;
  if (!info.privacyLevelOptions.includes('SELF_ONLY')) return undefined;
  return { ...info, privacyLevelOptions: ['SELF_ONLY'] };
};

const reconnectRequired = () => new TikTokPublishingError(
  'SOCIAL_ACCOUNT_RECONNECT_REQUIRED', 409, 'Connect this account again before posting to it.'
);
const creatorInfoUnavailable = () => new TikTokPublishingError(
  'TIKTOK_CREATOR_INFO_UNAVAILABLE', 503, 'TikTok publishing options could not be checked. Please try again.'
);

// A refused token or a missing permission needs a reconnect; anything else
// is tried again later. Throws TikTokPublishingError only.
export const readDirectTikTokCreatorInfo = async (
  { tokens, client, appAudited }: DirectTikTokCreatorInfoReader,
  connection: SocialConnection
): Promise<TikTokCreatorInfo> => {
  let info: TikTokCreatorInfo;
  try {
    info = await client.queryCreatorInfo(await tokens.getAccessToken(connection));
  } catch (error) {
    if (error instanceof TikTokReconnectRequiredError) throw reconnectRequired();
    if (error instanceof TikTokApiError && (error.kind === 'auth' || error.kind === 'scope')) throw reconnectRequired();
    if (error instanceof TikTokApiError && error.kind === 'bad_response') throw new TikTokPublishingError(
      'TIKTOK_CREATOR_INFO_INVALID', 502, 'TikTok publishing options could not be verified. Please try again.'
    );
    throw creatorInfoUnavailable();
  }
  const usable = limitTikTokCreatorInfoToAudit(info, appAudited);
  if (!usable) throw creatorInfoUnavailable();
  return usable;
};
