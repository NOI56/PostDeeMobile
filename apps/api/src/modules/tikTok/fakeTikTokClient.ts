import type { TikTokCreatorInfo } from '../socialConnections/postPeerTikTokClient.js';
import {
  TikTokApiError,
  planTikTokFileUpload,
  type TikTokClient,
  type TikTokDirectPostInfo,
  type TikTokPublishStatus,
  type TikTokScope,
  type TikTokTokenSet,
  type TikTokUploadChunkInput,
  type TikTokUserInfo,
  type TikTokVideoSource
} from './tikTokClient.js';

/**
 * Deterministic in-memory TikTok for tests (a scaffold, not TikTok).
 *
 * - `authorize` plays the member approving PostDee in TikTok and returns the
 *   one-time code the callback would receive.
 * - Tokens are sequential (`act_1`, `rft_1`); refreshing rotates the refresh
 *   token and the old one stops working, as TikTok does.
 * - Publishes start as PROCESSING_DOWNLOAD (pull) or PROCESSING_UPLOAD (file);
 *   `setPublishStatus` plays TikTok finishing or failing them.
 * - `uploadChunk` accepts the chunks of a FILE_UPLOAD in order (206, then
 *   201 for the last byte); `readUploads` lists what arrived.
 */
export type FakeTikTokClient = TikTokClient & {
  authorize: (input: {
    openId: string;
    displayName?: string;
    scopes?: readonly TikTokScope[];
    creatorInfo?: Partial<TikTokCreatorInfo>;
  }) => { code: string };
  setPublishStatus: (publishId: string, status: Partial<TikTokPublishStatus>) => void;
  setCreatorInfo: (openId: string, info: Partial<TikTokCreatorInfo>) => void;
  // Expire the access token now (the next API call answers access_token_invalid).
  expireAccessToken: (accessToken: string) => void;
  // The next client call rejects with this error instead of running.
  failNext: (error: Error) => void;
  readPublish: (publishId: string) => {
    openId: string;
    kind: 'direct' | 'inbox';
    postInfo?: TikTokDirectPostInfo;
    source: TikTokVideoSource;
  } | undefined;
  isRevoked: (accessToken: string) => boolean;
  // The chunks received for a publish, in order.
  readUploads: (publishId: string) => Array<{ firstByte: number; lastByte: number; totalBytes: number; bytes: Uint8Array }>;
  readonly calls: string[];
};

const defaultCreatorInfo = (openId: string, nickname: string): TikTokCreatorInfo => ({
  creatorAvatarUrl: `https://p16.tiktokcdn.test/${encodeURIComponent(openId)}.jpeg`,
  creatorUsername: `user_${openId}`,
  creatorNickname: nickname,
  privacyLevelOptions: ['SELF_ONLY'],
  commentDisabled: false,
  duetDisabled: false,
  stitchDisabled: false,
  maxVideoPostDurationSec: 600
});

const tokenLifetimeMs = 2 * 60 * 60 * 1000;
const refreshLifetimeMs = 180 * 24 * 60 * 60 * 1000;

export const createFakeTikTokClient = ({
  now = () => new Date('2026-11-26T00:00:00.000Z'),
  redirectUri = 'https://postdee.link/social-connections/tiktok/callback'
}: { now?: () => Date; redirectUri?: string } = {}): FakeTikTokClient => {
  type Grant = { openId: string; displayName: string; scopes: string[] };
  const codes = new Map<string, Grant>();
  const accessTokens = new Map<string, { grant: Grant; expiresAt: number }>();
  const refreshTokens = new Map<string, Grant>();
  const revoked = new Set<string>();
  const creatorInfos = new Map<string, TikTokCreatorInfo>();
  const publishes = new Map<string, {
    openId: string;
    kind: 'direct' | 'inbox';
    postInfo?: TikTokDirectPostInfo;
    source: TikTokVideoSource;
    status: TikTokPublishStatus;
    uploads: Array<{ firstByte: number; lastByte: number; totalBytes: number; bytes: Uint8Array }>;
  }>();
  const calls: string[] = [];
  let sequence = 0;
  let nextFailure: Error | undefined;

  const next = (prefix: string) => `${prefix}_${++sequence}`;

  const begin = (operation: string) => {
    calls.push(operation);
    if (nextFailure) {
      const failure = nextFailure;
      nextFailure = undefined;
      throw failure;
    }
  };

  const issue = (grant: Grant): TikTokTokenSet => {
    const accessToken = next('act');
    const refreshToken = next('rft');
    const issuedAt = now().getTime();
    accessTokens.set(accessToken, { grant, expiresAt: issuedAt + tokenLifetimeMs });
    refreshTokens.set(refreshToken, grant);
    return {
      accessToken,
      accessExpiresAt: new Date(issuedAt + tokenLifetimeMs),
      refreshToken,
      refreshExpiresAt: new Date(issuedAt + refreshLifetimeMs),
      openId: grant.openId,
      scopes: [...grant.scopes]
    };
  };

  const requireGrant = (operation: string, accessToken: string, scope?: TikTokScope): Grant => {
    const entry = accessTokens.get(accessToken);
    if (!entry || revoked.has(accessToken) || entry.expiresAt <= now().getTime()) {
      throw new TikTokApiError({ operation, status: 401, kind: 'auth', code: 'access_token_invalid' });
    }
    if (scope && !entry.grant.scopes.includes(scope)) {
      throw new TikTokApiError({ operation, status: 401, kind: 'scope', code: 'scope_not_authorized' });
    }
    return entry.grant;
  };

  const checkSource = (source: TikTokVideoSource) => {
    if (source.kind === 'PULL_FROM_URL') {
      if (!source.videoUrl.startsWith('https://')) throw new TypeError('TikTok pull URL must be https');
    } else {
      planTikTokFileUpload(source.videoSize);
    }
  };

  const startPublish = (openId: string, kind: 'direct' | 'inbox', source: TikTokVideoSource, postInfo?: TikTokDirectPostInfo) => {
    const publishId = next(kind === 'direct' ? 'v_pub' : 'v_inbox');
    publishes.set(publishId, {
      openId,
      kind,
      source,
      ...(postInfo ? { postInfo: { ...postInfo } } : {}),
      uploads: [],
      status: {
        status: source.kind === 'PULL_FROM_URL' ? 'PROCESSING_DOWNLOAD' : 'PROCESSING_UPLOAD',
        failReason: null,
        publicPostIds: []
      }
    });
    return {
      publishId,
      uploadUrl: source.kind === 'FILE_UPLOAD' ? `https://open-upload.tiktokapis.test/video/?upload_id=${publishId}` : null
    };
  };

  return {
    calls,
    authorize: ({ openId, displayName = 'TikTok Creator', scopes = ['user.info.basic', 'video.publish', 'video.upload'], creatorInfo }) => {
      const code = next('code');
      codes.set(code, { openId, displayName, scopes: [...scopes] });
      creatorInfos.set(openId, { ...defaultCreatorInfo(openId, displayName), ...creatorInfo });
      return { code };
    },
    setPublishStatus: (publishId, status) => {
      const publish = publishes.get(publishId);
      if (!publish) throw new Error(`Unknown fake TikTok publish ${publishId}`);
      publish.status = { ...publish.status, ...status };
    },
    setCreatorInfo: (openId, info) => {
      creatorInfos.set(openId, { ...(creatorInfos.get(openId) ?? defaultCreatorInfo(openId, 'TikTok Creator')), ...info });
    },
    expireAccessToken: (accessToken) => {
      const entry = accessTokens.get(accessToken);
      if (entry) entry.expiresAt = now().getTime();
    },
    failNext: (error) => {
      nextFailure = error;
    },
    readPublish: (publishId) => {
      const publish = publishes.get(publishId);
      if (!publish) return undefined;
      return {
        openId: publish.openId,
        kind: publish.kind,
        source: publish.source,
        ...(publish.postInfo ? { postInfo: { ...publish.postInfo } } : {})
      };
    },
    isRevoked: (accessToken) => revoked.has(accessToken),
    readUploads: (publishId) => (publishes.get(publishId)?.uploads ?? []).map((upload) => ({ ...upload })),
    buildAuthorizeUrl: ({ state, scopes }) => {
      const url = new URL('https://www.tiktok.com/v2/auth/authorize/');
      url.searchParams.set('client_key', 'fake-client-key');
      url.searchParams.set('scope', scopes.join(','));
      url.searchParams.set('response_type', 'code');
      url.searchParams.set('redirect_uri', redirectUri);
      url.searchParams.set('state', state);
      return url.toString();
    },
    exchangeCode: async ({ code }) => {
      begin('exchangeCode');
      const grant = codes.get(code);
      if (!grant) {
        throw new TikTokApiError({ operation: 'exchangeCode', status: 400, kind: 'auth', code: 'invalid_grant' });
      }
      codes.delete(code);
      return issue(grant);
    },
    refreshAccessToken: async (refreshToken) => {
      begin('refreshAccessToken');
      const grant = refreshTokens.get(refreshToken);
      if (!grant) {
        throw new TikTokApiError({ operation: 'refreshAccessToken', status: 400, kind: 'auth', code: 'invalid_grant' });
      }
      refreshTokens.delete(refreshToken);
      return issue(grant);
    },
    revokeAccessToken: async (accessToken) => {
      begin('revokeAccessToken');
      const entry = accessTokens.get(accessToken);
      revoked.add(accessToken);
      if (entry) {
        for (const [token, grant] of refreshTokens) {
          if (grant === entry.grant) refreshTokens.delete(token);
        }
      }
    },
    getUserInfo: async (accessToken): Promise<TikTokUserInfo> => {
      begin('getUserInfo');
      const grant = requireGrant('getUserInfo', accessToken);
      return { openId: grant.openId, displayName: grant.displayName, avatarUrl: creatorInfos.get(grant.openId)?.creatorAvatarUrl ?? null };
    },
    queryCreatorInfo: async (accessToken) => {
      begin('queryCreatorInfo');
      const grant = requireGrant('queryCreatorInfo', accessToken, 'video.publish');
      return { ...(creatorInfos.get(grant.openId) ?? defaultCreatorInfo(grant.openId, grant.displayName)) };
    },
    initDirectPost: async ({ accessToken, postInfo, source }) => {
      begin('initDirectPost');
      const grant = requireGrant('initDirectPost', accessToken, 'video.publish');
      checkSource(source);
      const info = creatorInfos.get(grant.openId) ?? defaultCreatorInfo(grant.openId, grant.displayName);
      if (!info.privacyLevelOptions.includes(postInfo.privacyLevel)) {
        throw new TikTokApiError({
          operation: 'initDirectPost', status: 400, kind: 'validation', code: 'privacy_level_option_mismatch'
        });
      }
      return startPublish(grant.openId, 'direct', source, postInfo);
    },
    initInboxUpload: async ({ accessToken, source }) => {
      begin('initInboxUpload');
      const grant = requireGrant('initInboxUpload', accessToken, 'video.upload');
      checkSource(source);
      return startPublish(grant.openId, 'inbox', source);
    },
    fetchPublishStatus: async ({ accessToken, publishId }) => {
      begin('fetchPublishStatus');
      const grant = requireGrant('fetchPublishStatus', accessToken);
      const publish = publishes.get(publishId);
      if (!publish || publish.openId !== grant.openId) {
        throw new TikTokApiError({ operation: 'fetchPublishStatus', status: 400, kind: 'validation', code: 'invalid_publish_id' });
      }
      return { ...publish.status, publicPostIds: [...publish.status.publicPostIds] };
    },
    uploadChunk: async ({ uploadUrl, chunk, firstByte, totalBytes }: TikTokUploadChunkInput) => {
      begin('uploadChunk');
      const publishId = new URL(uploadUrl).searchParams.get('upload_id') ?? '';
      const publish = publishes.get(publishId);
      if (!publish || publish.source.kind !== 'FILE_UPLOAD') {
        throw new TikTokApiError({ operation: 'uploadChunk', status: 403, kind: 'refused', code: 'upload_url_refused' });
      }
      const received = publish.uploads.reduce((sum, upload) => sum + upload.bytes.byteLength, 0);
      if (totalBytes !== publish.source.videoSize || firstByte !== received) {
        throw new TikTokApiError({ operation: 'uploadChunk', status: 416, kind: 'validation' });
      }
      const lastByte = firstByte + chunk.byteLength - 1;
      publish.uploads.push({ firstByte, lastByte, totalBytes, bytes: chunk.slice() });
      return { complete: lastByte === totalBytes - 1 };
    }
  };
};
