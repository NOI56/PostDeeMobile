import { parseRetryAfterMs } from '../postProxy/postProxyClient.js';
import { isTikTokPrivacyLevel, type TikTokPrivacyLevel } from '../posts/platformSettings.js';
import type { TikTokCreatorInfo } from '../socialConnections/postPeerTikTokClient.js';

/**
 * Typed adapter for PostDee's own TikTok for Developers app: Login Kit (OAuth
 * v2) and the Content Posting API (Direct Post, upload to inbox, chunk
 * upload, status). Used only with TIKTOK_PUBLISHER=direct.
 *
 * - Access tokens live 2 hours, refresh tokens 180 days, and every refresh
 *   returns a NEW refresh token: the caller must store it each time.
 * - Responses are parsed defensively; only the fields PostDee uses are read.
 * - Error messages never include the client secret, tokens, codes, request
 *   bodies or response bodies. `code` is TikTok's error code (a short
 *   snake_case word), kept for logs and for choosing the member message.
 */

export type TikTokScope = 'user.info.basic' | 'video.publish' | 'video.upload';

export type TikTokTokenSet = {
  accessToken: string;
  accessExpiresAt: Date;
  refreshToken: string;
  refreshExpiresAt: Date;
  openId: string;
  scopes: string[];
};

export type TikTokUserInfo = {
  openId: string;
  displayName: string | null;
  avatarUrl: string | null;
};

export type TikTokVideoSource =
  | { kind: 'PULL_FROM_URL'; videoUrl: string }
  | { kind: 'FILE_UPLOAD'; videoSize: number; chunkSize: number; totalChunkCount: number };

export type TikTokDirectPostInfo = {
  title: string;
  privacyLevel: TikTokPrivacyLevel;
  disableComment: boolean;
  disableDuet: boolean;
  disableStitch: boolean;
  brandContentToggle: boolean;
  brandOrganicToggle: boolean;
  isAigc: boolean;
  videoCoverTimestampMs?: number;
};

export type TikTokPublishInit = {
  publishId: string;
  // Only for FILE_UPLOAD: where the chunks are PUT, valid for 1 hour.
  uploadUrl: string | null;
};

export type TikTokPublishStatusValue =
  | 'PROCESSING_UPLOAD'
  | 'PROCESSING_DOWNLOAD'
  | 'SEND_TO_USER_INBOX'
  | 'PUBLISH_COMPLETE'
  | 'FAILED'
  // A value TikTok added later; treated as "still processing" by callers.
  | 'UNKNOWN';

export type TikTokPublishStatus = {
  status: TikTokPublishStatusValue;
  failReason: string | null;
  // Public post ids as exact decimal strings (they exceed 2^53).
  publicPostIds: string[];
};

// One FILE_UPLOAD chunk: bytes `firstByte` .. `firstByte + chunk.length - 1`
// of a `totalBytes` file, PUT to the init's upload URL.
export type TikTokUploadChunkInput = {
  uploadUrl: string;
  chunk: Uint8Array;
  firstByte: number;
  totalBytes: number;
};

export type TikTokClient = {
  buildAuthorizeUrl: (input: { state: string; scopes: readonly TikTokScope[]; codeChallenge?: string }) => string;
  exchangeCode: (input: { code: string; codeVerifier?: string }) => Promise<TikTokTokenSet>;
  refreshAccessToken: (refreshToken: string) => Promise<TikTokTokenSet>;
  revokeAccessToken: (accessToken: string) => Promise<void>;
  getUserInfo: (accessToken: string) => Promise<TikTokUserInfo>;
  queryCreatorInfo: (accessToken: string) => Promise<TikTokCreatorInfo>;
  initDirectPost: (input: {
    accessToken: string;
    postInfo: TikTokDirectPostInfo;
    source: TikTokVideoSource;
  }) => Promise<TikTokPublishInit>;
  initInboxUpload: (input: { accessToken: string; source: TikTokVideoSource }) => Promise<TikTokPublishInit>;
  fetchPublishStatus: (input: { accessToken: string; publishId: string }) => Promise<TikTokPublishStatus>;
  // 206: TikTok wants more chunks; 201 (or 200): the file is complete. A 403
  // means the upload URL expired (it lives 1 hour).
  uploadChunk: (input: TikTokUploadChunkInput) => Promise<{ complete: boolean }>;
};

/**
 * - auth: the member's token is invalid, expired or revoked (reconnect).
 * - scope: the member did not grant the scope this call needs (reconnect).
 * - client: PostDee's app credentials or redirect URI were refused (config).
 * - refused: TikTok declined the post (daily limit, spam risk, unaudited app,
 *   unverified media URL); retrying does not help.
 * - validation: the request was malformed or no longer matches creator info.
 * - rate_limited / unavailable: try again later.
 * - bad_response: TikTok answered with something PostDee cannot read.
 */
export type TikTokApiErrorKind =
  | 'auth'
  | 'scope'
  | 'client'
  | 'refused'
  | 'validation'
  | 'rate_limited'
  | 'unavailable'
  | 'bad_response';

const retryableKinds = new Set<TikTokApiErrorKind>(['rate_limited', 'unavailable']);

/** TikTok answered, but not with a usable success response. */
export class TikTokApiError extends Error {
  readonly status: number | undefined;
  readonly kind: TikTokApiErrorKind;
  readonly code: string | undefined;
  readonly retryable: boolean;
  readonly retryAfterMs: number | undefined;

  constructor({ operation, status, kind, code, retryAfterMs }: {
    operation: string;
    status?: number;
    kind: TikTokApiErrorKind;
    code?: string;
    retryAfterMs?: number;
  }) {
    super(`TikTok ${operation} failed (${kind}${code ? ` ${code}` : ''}${status === undefined ? '' : `, status ${status}`})`);
    this.name = 'TikTokApiError';
    this.status = status;
    this.kind = kind;
    this.code = code;
    this.retryable = retryableKinds.has(kind);
    this.retryAfterMs = retryAfterMs;
  }
}

/** No answer arrived; the outcome of a write is unknown. */
export class TikTokRequestError extends Error {
  readonly kind: 'timeout' | 'network';
  readonly retryable = true;

  constructor({ operation, kind }: { operation: string; kind: 'timeout' | 'network' }) {
    super(`TikTok ${operation} did not complete (${kind}); the outcome is unknown`);
    this.name = 'TikTokRequestError';
    this.kind = kind;
  }
}

type FetchResponse = {
  ok: boolean;
  status: number;
  headers: { get: (name: string) => string | null };
  text: () => Promise<string>;
};

export type TikTokFetch = (url: string, init: RequestInit) => Promise<FetchResponse>;

const maxResponseCharacters = 256 * 1024;
const maxTitleUtf16Units = 2200;
const mb = 1024 * 1024;
const uploadChunkBytes = 10 * mb;
const maxVideoBytes = 4 * 1024 * mb;
const maxChunkCount = 1000;

/**
 * Chunk plan for FILE_UPLOAD. TikTok wants 5-64 MB chunks (the last one may
 * hold the remainder, up to 128 MB) and one chunk for small files. PostDee
 * uses 10 MB chunks so a worker never holds more than ~20 MB in memory.
 */
export const planTikTokFileUpload = (videoSize: number) => {
  if (!Number.isSafeInteger(videoSize) || videoSize <= 0 || videoSize > maxVideoBytes) {
    throw new RangeError('TikTok video size must be 1 byte to 4 GB');
  }
  if (videoSize < uploadChunkBytes) {
    return { videoSize, chunkSize: videoSize, totalChunkCount: 1 };
  }
  // The remainder joins the last chunk, which stays between 10 and 20 MB.
  return { videoSize, chunkSize: uploadChunkBytes, totalChunkCount: Math.floor(videoSize / uploadChunkBytes) };
};

const readRecord = (value: unknown): Record<string, unknown> | undefined =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;

const readString = (value: unknown, maxLength = 4096): string | undefined =>
  typeof value === 'string' && value.trim() && value.length <= maxLength ? value.trim() : undefined;

const readPositiveInteger = (value: unknown): number | undefined =>
  typeof value === 'number' && Number.isSafeInteger(value) && value > 0 ? value : undefined;

const isHttpsUrl = (value: string): boolean => {
  if (value.includes('\\')) return false;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && Boolean(url.hostname) && !url.username && !url.password;
  } catch {
    return false;
  }
};

// TikTok error codes are short snake_case words; anything else is dropped so
// no echoed value can reach a log.
const readErrorCode = (value: unknown): string | undefined => {
  const code = typeof value === 'string' ? value.trim() : '';
  return /^[a-z][a-z0-9_.]{0,99}$/i.test(code) ? code : undefined;
};

const authCodes = new Set(['access_token_invalid', 'invalid_grant', 'access_denied', 'token_expired', 'invalid_token']);
const scopeCodes = new Set(['scope_not_authorized', 'scope_permission_missed']);
const clientCodes = new Set(['invalid_client', 'unauthorized_client', 'client_key_invalid', 'invalid_redirect_uri']);
const refusedCodePrefixes = ['spam_risk', 'unaudited_client', 'url_ownership', 'reached_active_user_cap'];

const classify = (status: number | undefined, code: string | undefined): TikTokApiErrorKind => {
  if (code === 'rate_limit_exceeded' || status === 429) return 'rate_limited';
  if (code && authCodes.has(code)) return 'auth';
  if (code && scopeCodes.has(code)) return 'scope';
  if (code && clientCodes.has(code)) return 'client';
  if (code && refusedCodePrefixes.some((prefix) => code.startsWith(prefix))) return 'refused';
  if (status !== undefined && (status === 408 || status >= 500)) return 'unavailable';
  if (code === 'internal_error') return 'unavailable';
  if (status === 401) return 'auth';
  if (status === 403) return 'refused';
  return 'validation';
};

const statusValues = new Set<TikTokPublishStatusValue>([
  'PROCESSING_UPLOAD', 'PROCESSING_DOWNLOAD', 'SEND_TO_USER_INBOX', 'PUBLISH_COMPLETE', 'FAILED'
]);

// JSON numbers above 2^53 lose digits. Quote the public post ids before
// parsing so they survive as exact strings.
const quotePostIds = (text: string): string =>
  text.replace(/("publicaly_available_post_id"\s*:\s*\[)([^\]]*)(\])/g, (_match, open: string, body: string, close: string) =>
    `${open}${body.replace(/(^|,)\s*(\d+)\s*(?=,|$)/g, '$1"$2"')}${close}`);

// Checks one chunk's place in the file before it is sent.
const readChunkRange = ({ chunk, firstByte, totalBytes }: Omit<TikTokUploadChunkInput, 'uploadUrl'>) => {
  if (!(chunk instanceof Uint8Array) || chunk.byteLength === 0 ||
      !Number.isSafeInteger(firstByte) || firstByte < 0 ||
      !Number.isSafeInteger(totalBytes) || totalBytes <= 0 || totalBytes > maxVideoBytes ||
      firstByte + chunk.byteLength > totalBytes) {
    throw new RangeError('TikTok upload chunk is outside the file');
  }
  return { lastByte: firstByte + chunk.byteLength - 1 };
};

export const tikTokUploadChunkHeaders = (input: Omit<TikTokUploadChunkInput, 'uploadUrl'>): Record<string, string> => {
  const { lastByte } = readChunkRange(input);
  return {
    'Content-Type': 'video/mp4',
    'Content-Length': String(input.chunk.byteLength),
    'Content-Range': `bytes ${input.firstByte}-${lastByte}/${input.totalBytes}`
  };
};

export const createTikTokClient = ({
  clientKey,
  clientSecret,
  redirectUri,
  apiBaseUrl = 'https://open.tiktokapis.com',
  authBaseUrl = 'https://www.tiktok.com',
  fetchImpl = fetch as unknown as TikTokFetch,
  timeoutMs = 30_000,
  uploadTimeoutMs = 120_000,
  now = () => Date.now()
}: {
  clientKey: string;
  clientSecret: string;
  redirectUri: string;
  apiBaseUrl?: string;
  authBaseUrl?: string;
  fetchImpl?: TikTokFetch;
  timeoutMs?: number;
  // One chunk PUT (at most ~20 MB).
  uploadTimeoutMs?: number;
  now?: () => number;
}): TikTokClient => {
  const key = typeof clientKey === 'string' ? clientKey.trim() : '';
  const secret = typeof clientSecret === 'string' ? clientSecret.trim() : '';
  if (!key) throw new Error('TikTok client key is required');
  if (!secret) throw new Error('TikTok client secret is required');
  if (typeof redirectUri !== 'string' || !redirectUri.trim()) throw new Error('TikTok redirect URI is required');
  const apiRoot = apiBaseUrl.replace(/\/+$/, '');
  const authRoot = authBaseUrl.replace(/\/+$/, '');

  const send = async (operation: string, url: string, init: {
    method: 'GET' | 'POST' | 'PUT';
    headers: Record<string, string>;
    body?: string | Uint8Array;
  }, requestTimeoutMs = timeoutMs): Promise<{ response: FetchResponse; text: string }> => {
    const controller = new AbortController();
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      controller.abort();
    }, Math.max(1, requestTimeoutMs));
    try {
      try {
        const response = await fetchImpl(url, {
          method: init.method,
          headers: init.headers,
          redirect: 'error',
          signal: controller.signal,
          ...(init.body !== undefined ? { body: init.body as RequestInit['body'] } : {})
        });
        const text = await response.text();
        return { response, text };
      } catch {
        // The underlying error can carry request details; keep only the kind.
        throw new TikTokRequestError({ operation, kind: timedOut ? 'timeout' : 'network' });
      }
    } finally {
      clearTimeout(timer);
    }
  };

  const unparsable = Symbol('unparsable');

  const parseJson = (operation: string, status: number, text: string): unknown => {
    if (text.length > maxResponseCharacters) {
      throw new TikTokApiError({ operation, status, kind: 'bad_response' });
    }
    if (!text.trim()) return undefined;
    try {
      return JSON.parse(quotePostIds(text)) as unknown;
    } catch {
      return unparsable;
    }
  };

  // OAuth endpoints answer { access_token, ... } or { error, error_description }.
  const oauthRequest = async (operation: string, path: string, form: Record<string, string>): Promise<unknown> => {
    const { response, text } = await send(operation, `${apiRoot}${path}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Cache-Control': 'no-cache',
        Accept: 'application/json'
      },
      body: new URLSearchParams(form).toString()
    });
    const payload = parseJson(operation, response.status, text);
    const record = readRecord(payload);
    const code = readErrorCode(record?.error);
    if (!response.ok || code) {
      throw new TikTokApiError({
        operation,
        status: response.status,
        kind: classify(response.ok ? undefined : response.status, code),
        ...(code ? { code } : {}),
        ...(response.status === 429
          ? { retryAfterMs: parseRetryAfterMs(response.headers.get('retry-after'), now()) }
          : {})
      });
    }
    if (payload === unparsable) throw new TikTokApiError({ operation, status: response.status, kind: 'bad_response' });
    return payload;
  };

  // Open API endpoints answer { data, error: { code: "ok" | <code>, ... } }.
  const apiRequest = async (operation: string, {
    method, path, query, accessToken, body
  }: {
    method: 'GET' | 'POST';
    path: string;
    query?: Record<string, string>;
    accessToken: string;
    body?: unknown;
  }): Promise<Record<string, unknown>> => {
    const token = typeof accessToken === 'string' ? accessToken.trim() : '';
    if (!token) throw new TypeError('TikTok access token is required');
    const search = new URLSearchParams(query ?? {}).toString();
    const { response, text } = await send(operation, `${apiRoot}${path}${search ? `?${search}` : ''}`, {
      method,
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: 'application/json',
        ...(method === 'POST' ? { 'Content-Type': 'application/json; charset=UTF-8' } : {})
      },
      ...(method === 'POST' ? { body: JSON.stringify(body ?? {}) } : {})
    });
    const payload = parseJson(operation, response.status, text);
    const record = readRecord(payload);
    const error = readRecord(record?.error);
    const rawCode = typeof error?.code === 'string' ? error.code.trim() : undefined;
    const code = rawCode === 'ok' ? undefined : readErrorCode(rawCode);
    if (!response.ok || (rawCode !== undefined && rawCode !== 'ok')) {
      throw new TikTokApiError({
        operation,
        status: response.status,
        kind: classify(response.ok ? undefined : response.status, code),
        ...(code ? { code } : {}),
        ...(response.status === 429 || code === 'rate_limit_exceeded'
          ? { retryAfterMs: parseRetryAfterMs(response.headers.get('retry-after'), now()) }
          : {})
      });
    }
    const data = readRecord(record?.data);
    if (payload === unparsable || !data) {
      throw new TikTokApiError({ operation, status: response.status, kind: 'bad_response' });
    }
    return data;
  };

  const parseTokenSet = (operation: string, payload: unknown): TikTokTokenSet => {
    const record = readRecord(payload);
    const accessToken = readString(record?.access_token);
    const refreshToken = readString(record?.refresh_token);
    const openId = readString(record?.open_id, 256);
    const expiresIn = readPositiveInteger(record?.expires_in);
    const refreshExpiresIn = readPositiveInteger(record?.refresh_expires_in);
    const scope = typeof record?.scope === 'string' ? record.scope : '';
    if (!accessToken || !refreshToken || !openId || !expiresIn || !refreshExpiresIn) {
      throw new TikTokApiError({ operation, kind: 'bad_response' });
    }
    const issuedAt = now();
    return {
      accessToken,
      accessExpiresAt: new Date(issuedAt + expiresIn * 1000),
      refreshToken,
      refreshExpiresAt: new Date(issuedAt + refreshExpiresIn * 1000),
      openId,
      scopes: scope.split(',').map((entry) => entry.trim()).filter((entry) => entry.length > 0)
    };
  };

  const parseCreatorInfo = (operation: string, data: Record<string, unknown>): TikTokCreatorInfo => {
    const creatorAvatarUrl = readString(data.creator_avatar_url, 2048);
    const creatorUsername = readString(data.creator_username, 256);
    const creatorNickname = readString(data.creator_nickname, 256);
    const options = data.privacy_level_options;
    const duration = readPositiveInteger(data.max_video_post_duration_sec);
    if (
      !creatorAvatarUrl || !isHttpsUrl(creatorAvatarUrl) || !creatorUsername || !creatorNickname ||
      !Array.isArray(options) || options.length < 1 || options.length > 4 ||
      !options.every(isTikTokPrivacyLevel) || new Set(options).size !== options.length ||
      typeof data.comment_disabled !== 'boolean' || typeof data.duet_disabled !== 'boolean' ||
      typeof data.stitch_disabled !== 'boolean' || !duration
    ) {
      throw new TikTokApiError({ operation, kind: 'bad_response' });
    }
    return {
      creatorAvatarUrl,
      creatorUsername,
      creatorNickname,
      privacyLevelOptions: options,
      commentDisabled: data.comment_disabled,
      duetDisabled: data.duet_disabled,
      stitchDisabled: data.stitch_disabled,
      maxVideoPostDurationSec: duration
    };
  };

  const buildSourceInfo = (source: TikTokVideoSource): Record<string, unknown> => {
    if (source.kind === 'PULL_FROM_URL') {
      if (typeof source.videoUrl !== 'string' || !isHttpsUrl(source.videoUrl.trim())) {
        throw new TypeError('TikTok pull URL must be https');
      }
      return { source: 'PULL_FROM_URL', video_url: source.videoUrl.trim() };
    }
    if (source.kind === 'FILE_UPLOAD') {
      const plan = planTikTokFileUpload(source.videoSize);
      if (source.chunkSize !== plan.chunkSize || source.totalChunkCount !== plan.totalChunkCount ||
          plan.totalChunkCount > maxChunkCount) {
        throw new TypeError('TikTok file upload chunks must come from planTikTokFileUpload');
      }
      return {
        source: 'FILE_UPLOAD',
        video_size: plan.videoSize,
        chunk_size: plan.chunkSize,
        total_chunk_count: plan.totalChunkCount
      };
    }
    throw new TypeError('Unsupported TikTok video source');
  };

  const parsePublishInit = (operation: string, data: Record<string, unknown>, source: TikTokVideoSource): TikTokPublishInit => {
    const publishId = readString(data.publish_id, 256);
    const uploadUrl = readString(data.upload_url, 2048);
    if (!publishId || (source.kind === 'FILE_UPLOAD' && (!uploadUrl || !isHttpsUrl(uploadUrl)))) {
      throw new TikTokApiError({ operation, kind: 'bad_response' });
    }
    return { publishId, uploadUrl: source.kind === 'FILE_UPLOAD' ? uploadUrl! : null };
  };

  return {
    buildAuthorizeUrl: ({ state, scopes, codeChallenge }) => {
      if (typeof state !== 'string' || !state.trim()) throw new TypeError('TikTok OAuth state is required');
      if (!Array.isArray(scopes) || scopes.length === 0) throw new TypeError('TikTok OAuth scopes are required');
      const url = new URL(`${authRoot}/v2/auth/authorize/`);
      url.searchParams.set('client_key', key);
      url.searchParams.set('scope', [...new Set(scopes)].join(','));
      url.searchParams.set('response_type', 'code');
      url.searchParams.set('redirect_uri', redirectUri.trim());
      url.searchParams.set('state', state.trim());
      if (codeChallenge) {
        url.searchParams.set('code_challenge', codeChallenge);
        url.searchParams.set('code_challenge_method', 'S256');
      }
      return url.toString();
    },
    exchangeCode: async ({ code, codeVerifier }) => {
      const operation = 'exchangeCode';
      if (typeof code !== 'string' || !code.trim()) throw new TypeError('TikTok authorization code is required');
      const payload = await oauthRequest(operation, '/v2/oauth/token/', {
        client_key: key,
        client_secret: secret,
        code: code.trim(),
        grant_type: 'authorization_code',
        redirect_uri: redirectUri.trim(),
        ...(codeVerifier ? { code_verifier: codeVerifier } : {})
      });
      return parseTokenSet(operation, payload);
    },
    refreshAccessToken: async (refreshToken) => {
      const operation = 'refreshAccessToken';
      if (typeof refreshToken !== 'string' || !refreshToken.trim()) throw new TypeError('TikTok refresh token is required');
      const payload = await oauthRequest(operation, '/v2/oauth/token/', {
        client_key: key,
        client_secret: secret,
        grant_type: 'refresh_token',
        refresh_token: refreshToken.trim()
      });
      return parseTokenSet(operation, payload);
    },
    revokeAccessToken: async (accessToken) => {
      if (typeof accessToken !== 'string' || !accessToken.trim()) throw new TypeError('TikTok access token is required');
      await oauthRequest('revokeAccessToken', '/v2/oauth/revoke/', {
        client_key: key,
        client_secret: secret,
        token: accessToken.trim()
      });
    },
    getUserInfo: async (accessToken) => {
      const operation = 'getUserInfo';
      const data = await apiRequest(operation, {
        method: 'GET',
        path: '/v2/user/info/',
        query: { fields: 'open_id,avatar_url,display_name' },
        accessToken
      });
      const user = readRecord(data.user);
      const openId = readString(user?.open_id, 256);
      if (!user || !openId) throw new TikTokApiError({ operation, kind: 'bad_response' });
      const avatarUrl = readString(user.avatar_url, 2048);
      return {
        openId,
        displayName: readString(user.display_name, 256) ?? null,
        avatarUrl: avatarUrl && isHttpsUrl(avatarUrl) ? avatarUrl : null
      };
    },
    queryCreatorInfo: async (accessToken) => {
      const operation = 'queryCreatorInfo';
      const data = await apiRequest(operation, {
        method: 'POST',
        path: '/v2/post/publish/creator_info/query/',
        accessToken
      });
      return parseCreatorInfo(operation, data);
    },
    initDirectPost: async ({ accessToken, postInfo, source }) => {
      const operation = 'initDirectPost';
      if (typeof postInfo.title !== 'string' || postInfo.title.length > maxTitleUtf16Units) {
        throw new TypeError('TikTok caption must be at most 2200 UTF-16 units');
      }
      if (!isTikTokPrivacyLevel(postInfo.privacyLevel)) throw new TypeError('Unsupported TikTok privacy level');
      if (postInfo.videoCoverTimestampMs !== undefined &&
          (!Number.isSafeInteger(postInfo.videoCoverTimestampMs) || postInfo.videoCoverTimestampMs < 0 ||
           postInfo.videoCoverTimestampMs > 2_147_483_647)) {
        throw new TypeError('TikTok cover timestamp must be a non-negative int32');
      }
      const sourceInfo = buildSourceInfo(source);
      const data = await apiRequest(operation, {
        method: 'POST',
        path: '/v2/post/publish/video/init/',
        accessToken,
        body: {
          post_info: {
            title: postInfo.title,
            privacy_level: postInfo.privacyLevel,
            disable_comment: postInfo.disableComment === true,
            disable_duet: postInfo.disableDuet === true,
            disable_stitch: postInfo.disableStitch === true,
            brand_content_toggle: postInfo.brandContentToggle === true,
            brand_organic_toggle: postInfo.brandOrganicToggle === true,
            is_aigc: postInfo.isAigc === true,
            ...(postInfo.videoCoverTimestampMs !== undefined
              ? { video_cover_timestamp_ms: postInfo.videoCoverTimestampMs }
              : {})
          },
          source_info: sourceInfo
        }
      });
      return parsePublishInit(operation, data, source);
    },
    initInboxUpload: async ({ accessToken, source }) => {
      const operation = 'initInboxUpload';
      const sourceInfo = buildSourceInfo(source);
      const data = await apiRequest(operation, {
        method: 'POST',
        path: '/v2/post/publish/inbox/video/init/',
        accessToken,
        body: { source_info: sourceInfo }
      });
      return parsePublishInit(operation, data, source);
    },
    fetchPublishStatus: async ({ accessToken, publishId }) => {
      const operation = 'fetchPublishStatus';
      if (typeof publishId !== 'string' || !publishId.trim()) throw new TypeError('TikTok publish id is required');
      const data = await apiRequest(operation, {
        method: 'POST',
        path: '/v2/post/publish/status/fetch/',
        accessToken,
        body: { publish_id: publishId.trim() }
      });
      const rawStatus = readString(data.status, 64);
      if (!rawStatus) throw new TikTokApiError({ operation, kind: 'bad_response' });
      const ids = data.publicaly_available_post_id;
      return {
        status: statusValues.has(rawStatus as TikTokPublishStatusValue)
          ? (rawStatus as TikTokPublishStatusValue)
          : 'UNKNOWN',
        failReason: readErrorCode(data.fail_reason) ?? null,
        publicPostIds: Array.isArray(ids)
          ? ids.filter((id): id is string => typeof id === 'string' && /^\d{1,20}$/.test(id))
          : []
      };
    },
    uploadChunk: async ({ uploadUrl, chunk, firstByte, totalBytes }) => {
      const operation = 'uploadChunk';
      const url = typeof uploadUrl === 'string' ? uploadUrl.trim() : '';
      if (!isHttpsUrl(url)) throw new TypeError('TikTok upload URL must be https');
      const headers = tikTokUploadChunkHeaders({ chunk, firstByte, totalBytes });
      // The upload URL is signed: it never reaches a log or an error.
      const { response } = await send(operation, url, { method: 'PUT', headers, body: chunk }, uploadTimeoutMs);
      if (response.status === 206) return { complete: false };
      if (response.status === 201 || response.status === 200) return { complete: true };
      throw new TikTokApiError({
        operation,
        status: response.status,
        kind: response.status === 429 ? 'rate_limited'
          : response.status === 408 || response.status >= 500 ? 'unavailable'
            // The upload URL expired (1 hour) or was refused.
            : response.status === 403 ? 'refused'
              : 'validation',
        ...(response.status === 403 ? { code: 'upload_url_refused' } : {}),
        ...(response.status === 429 ? { retryAfterMs: parseRetryAfterMs(response.headers.get('retry-after'), now()) } : {})
      });
    }
  };
};
