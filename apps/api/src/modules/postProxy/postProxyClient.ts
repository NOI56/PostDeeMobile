/**
 * Typed adapter for the PostProxy REST API (https://api.postproxy.dev, spec
 * version 2026-09-21). PostProxy is the planned replacement for PostPeer; this
 * client is not wired into connecting or publishing yet.
 *
 * - Profile group = one tenant (one PostDee account set). It holds at most one
 *   profile per platform.
 * - `POST /api/profile_groups/:id/initialize_connection` returns the OAuth URL.
 * - Profiles are connected social accounts; Facebook Pages are "placements".
 * - Posts are created with an `Idempotency-Key` (kept 24 h by PostProxy).
 *
 * Responses are parsed defensively: only the fields PostDee uses are read, and
 * a response without them is rejected as `bad_response`. Error messages never
 * include the API key, request bodies, or response bodies.
 */

import {
  maxPostProxyStatsPostIds,
  parsePostProxyPostStats,
  type PostProxyPostStats
} from './postProxyPostStats.js';

export type PostProxyPlatform = 'tiktok' | 'youtube' | 'instagram' | 'facebook' | 'threads';

export const postProxyPlatforms: readonly PostProxyPlatform[] = ['tiktok', 'youtube', 'instagram', 'facebook', 'threads'];

export type PostProxyProfileStatus = 'active' | 'expired' | 'inactive';

export type PostProxyProfileGroup = {
  id: string;
  name?: string;
  profilesCount?: number;
};

export type PostProxyProfile = {
  id: string;
  name?: string;
  username: string | null;
  platformId: string | null;
  // Unknown future values are reported as 'inactive' so they never read as ready.
  status: PostProxyProfileStatus;
  inactiveReason: string | null;
  platform: string;
  profileGroupId?: string;
  expiresAt: string | null;
  avatarUrl: string | null;
  platformUrl: string | null;
  placementsSyncStatus: string | null;
};

export type PostProxyPlacement = {
  // Null only for placements without a platform id (LinkedIn personal profile).
  id: string | null;
  name: string;
  avatarUrl: string | null;
};

export type PostProxyPostMedia = {
  id: string;
  status?: string;
  errorMessage: string | null;
  url: string | null;
};

export type PostProxyErrorDetails = {
  platformErrorCode: string | null;
  platformErrorSubcode: string | null;
  platformErrorMessage: string | null;
  postproxyNote: string | null;
};

export type PostProxyPostPlatform = {
  platform: string;
  profileId?: string;
  status?: string;
  error: string | null;
  errorDetails: PostProxyErrorDetails | null;
  attemptedAt: string | null;
  permalink: string | null;
};

export type PostProxyPost = {
  id: string;
  status?: string;
  draft: boolean;
  scheduledAt: string | null;
  createdAt?: string;
  media: PostProxyPostMedia[];
  platforms: PostProxyPostPlatform[];
};

export type PostProxyPlatformParameters = Partial<Record<PostProxyPlatform, Record<string, unknown>>>;

export type PostProxyCreatePostInput = {
  groupId: string;
  body: string;
  scheduledAt?: string;
  draft?: boolean;
  profileIds: string[];
  mediaUrls: string[];
  platforms?: PostProxyPlatformParameters;
  idempotencyKey: string;
};

export type PostProxyUpdatePostInput = {
  body?: string;
  scheduledAt?: string;
  draft?: boolean;
  platforms?: PostProxyPlatformParameters;
  profileIds?: string[];
  mediaUrls?: string[];
};

export type PostProxyDeleteResult = 'deleted' | 'not_found';

// One comment of a post (Comments API, read 2026-12-18), with only what
// first comment checks need. `body` is held in memory to find the member's
// own comment and is never stored or logged; author fields are not read.
export type PostProxyComment = {
  id: string;
  body: string | null;
  // synced, pending, published, failed, failed_waiting_for_retry,
  // delivery_unconfirmed, or a value PostProxy adds later.
  status?: string;
  // TikTok's `platform_data.pinned`, when PostProxy reports it.
  pinned?: boolean;
  // `error_details.postproxy_note` is present: for a failed comment PostProxy
  // may be saying it could have been posted after all. The text is not kept.
  providerNote: boolean;
  // Every reply under a top-level comment, flattened; replies have none.
  replies: PostProxyComment[];
};

export type PostProxyCommentPage = {
  comments: PostProxyComment[];
  total?: number;
  page?: number;
  perPage?: number;
};

export type PostProxyClient = {
  createProfileGroup: (input: { name: string; idempotencyKey: string }) => Promise<PostProxyProfileGroup>;
  getProfileGroup: (id: string) => Promise<PostProxyProfileGroup>;
  deleteProfileGroup: (id: string) => Promise<PostProxyDeleteResult>;
  initializeConnection: (input: {
    groupId: string;
    platform: PostProxyPlatform;
    redirectUrl: string;
    refreshConnection?: boolean;
    onboarding?: 'instagram' | 'facebook';
    idempotencyKey?: string;
  }) => Promise<{ url: string }>;
  listProfiles: (input: { groupId: string }) => Promise<PostProxyProfile[]>;
  getProfile: (id: string) => Promise<PostProxyProfile>;
  deleteProfile: (id: string) => Promise<PostProxyDeleteResult>;
  listPlacements: (profileId: string) => Promise<PostProxyPlacement[]>;
  createPost: (input: PostProxyCreatePostInput) => Promise<PostProxyPost>;
  getPost: (id: string, options?: { groupId?: string }) => Promise<PostProxyPost>;
  updatePost: (
    id: string,
    input: PostProxyUpdatePostInput,
    options?: { idempotencyKey?: string; groupId?: string }
  ) => Promise<PostProxyPost>;
  deletePost: (id: string, options?: { groupId?: string }) => Promise<PostProxyDeleteResult>;
  // Every stats snapshot of up to 50 posts (postProxyPostStats.ts). Posts
  // PostProxy has no stats for are simply absent from the answer.
  getPostStats: (input: { postIds: string[] }) => Promise<PostProxyPostStats[]>;
  // One page of a post's top-level comments on one profile, each with its
  // replies (`from`: only comments PostProxy received at or after it). 405
  // (unsupported platform, or a TikTok profile connected before 2026-09-30)
  // and 404 reject like any other answer.
  listPostComments: (input: {
    postId: string; profileId: string; page?: number; perPage?: number; from?: string;
  }) => Promise<PostProxyCommentPage>;
  // Asks PostProxy to pin a comment (TikTok only, asynchronous). `accepted`
  // is false only when PostProxy says so.
  pinComment: (input: { postId: string; commentId: string; profileId: string }) => Promise<{ accepted: boolean }>;
};

export type PostProxyApiErrorKind =
  | 'unauthorized'
  | 'not_found'
  | 'conflict'
  | 'validation'
  | 'rate_limited'
  | 'unavailable'
  | 'bad_response';

const retryableApiErrorKinds = new Set<PostProxyApiErrorKind>(['conflict', 'rate_limited', 'unavailable']);

/** PostProxy answered, but not with a usable success response. */
export class PostProxyApiError extends Error {
  // The client method that failed, such as `createProfileGroup`. Never a value.
  readonly operation: string;
  readonly status: number | undefined;
  readonly kind: PostProxyApiErrorKind;
  readonly retryable: boolean;
  readonly retryAfterMs: number | undefined;
  // Sanitized validation and conflict messages from PostProxy (each at most
  // 300 characters).
  readonly messages: readonly string[];
  // PostProxy refused because of the account's plan (for example the Free
  // plan's profile groups are used up). Only the flag is kept, not its text.
  readonly limitReached: boolean;

  constructor({ operation, status, kind, retryAfterMs, messages = [], limitReached = false }: {
    operation: string;
    status?: number;
    kind: PostProxyApiErrorKind;
    retryAfterMs?: number;
    messages?: string[];
    limitReached?: boolean;
  }) {
    super(`PostProxy ${operation} failed (${kind}${status === undefined ? '' : `, status ${status}`})`);
    this.name = 'PostProxyApiError';
    this.operation = operation;
    this.status = status;
    this.kind = kind;
    this.retryable = retryableApiErrorKinds.has(kind);
    this.retryAfterMs = retryAfterMs;
    this.messages = messages;
    this.limitReached = limitReached;
  }
}

// Plain booleans, not type guards: a guard would narrow a PostProxyApiError
// to `never` wherever the answer is false.

/** PostProxy answered 403: refused, but not necessarily our API key. */
export const isPostProxyForbidden = (error: unknown): boolean =>
  error instanceof PostProxyApiError && error.kind === 'unauthorized' && error.status === 403;

/** PostProxy refused our API key (401, or an 'unauthorized' error without a 403). */
export const isPostProxyKeyRefused = (error: unknown): boolean =>
  error instanceof PostProxyApiError && error.kind === 'unauthorized' && error.status !== 403;

/** No answer arrived; the outcome of a write is unknown. */
export class PostProxyRequestError extends Error {
  readonly operation: string;
  readonly kind: 'timeout' | 'network';
  readonly retryable = true;

  constructor({ operation, kind }: { operation: string; kind: 'timeout' | 'network' }) {
    super(`PostProxy ${operation} did not complete (${kind}); the outcome is unknown`);
    this.name = 'PostProxyRequestError';
    this.operation = operation;
    this.kind = kind;
  }
}

type FetchResponse = {
  ok: boolean;
  status: number;
  headers: { get: (name: string) => string | null };
  text: () => Promise<string>;
};

export type PostProxyFetch = (url: string, init: RequestInit) => Promise<FetchResponse>;

const maxResponseCharacters = 2 * 1024 * 1024;
const maxValidationMessages = 10;
const maxValidationMessageLength = 300;
// "Profile group limit reached", "Upgrade your plan", "quota exceeded".
const planLimitPattern = /\b(?:limits?|upgrade|quota|plan)\b/i;
const maxListPages = 10;
const minRetryAfterMs = 1_000;
const maxRetryAfterMs = 10 * 60 * 1_000;

const readRecord = (value: unknown): Record<string, unknown> | undefined =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;

const readString = (value: unknown): string | undefined =>
  typeof value === 'string' && value.trim() ? value.trim() : undefined;

const readNullableString = (value: unknown): string | null => readString(value) ?? null;

const readNonNegativeInteger = (value: unknown): number | undefined =>
  typeof value === 'number' && Number.isInteger(value) && value >= 0 ? value : undefined;

const requireId = (value: string): string => {
  if (typeof value !== 'string' || !value.trim()) {
    throw new TypeError('PostProxy resource id is required');
  }
  return value.trim();
};

const requirePathId = (value: string): string => encodeURIComponent(requireId(value));

const requireIdempotencyKey = (value: string | undefined): string => {
  const key = typeof value === 'string' ? value.trim() : '';
  if (!key || key.length > 255) {
    throw new TypeError('PostProxy idempotency key must be 1-255 characters');
  }
  return key;
};

export const parseRetryAfterMs = (header: string | null, nowMs: number): number | undefined => {
  const value = header?.trim();
  if (!value) return undefined;
  let delayMs: number | undefined;
  if (/^\d+$/.test(value)) {
    delayMs = Number(value) * 1_000;
  } else {
    const dateMs = Date.parse(value);
    delayMs = Number.isNaN(dateMs) ? undefined : dateMs - nowMs;
  }
  if (delayMs === undefined || !Number.isFinite(delayMs)) return undefined;
  return Math.min(maxRetryAfterMs, Math.max(minRetryAfterMs, delayMs));
};

// 401 and 403 share the 'unauthorized' kind, which connect and cleanup
// callers treat as provider-wide. A 403 is not always about our key: it also
// answers account-wide refusals such as a plan limit (Staging 2026-11-28,
// "Profile group limit reached. Upgrade your plan.") and may answer a
// refusal of one member's post, so publishing tells the two apart with the
// helpers below.
const classifyStatus = (status: number): PostProxyApiErrorKind => {
  if (status === 401 || status === 403) return 'unauthorized';
  if (status === 404) return 'not_found';
  if (status === 409) return 'conflict';
  if (status === 429) return 'rate_limited';
  if (status === 408 || status >= 500) return 'unavailable';
  return 'validation';
};

const profileStatuses = new Set<PostProxyProfileStatus>(['active', 'expired', 'inactive']);

export const createPostProxyClient = ({
  apiKey,
  baseUrl,
  fetchImpl = fetch as unknown as PostProxyFetch,
  timeoutMs = 30_000,
  now = () => Date.now()
}: {
  apiKey: string;
  baseUrl: string;
  fetchImpl?: PostProxyFetch;
  timeoutMs?: number;
  now?: () => number;
}): PostProxyClient => {
  const key = typeof apiKey === 'string' ? apiKey.trim() : '';
  if (!key) {
    throw new Error('PostProxy API key is required');
  }
  const root = baseUrl.replace(/\/+$/, '');

  // PostProxy may echo request values in validation errors; never let the key
  // or control characters through.
  const sanitizeMessage = (value: string): string =>
    value
      .split(key).join('[redacted]')
      // eslint-disable-next-line no-control-regex -- strips control characters from provider errors
      .replace(/[\u0000-\u001f\u007f]+/g, ' ')
      .replace(/\s+/g, ' ')
      .trim()
      .slice(0, maxValidationMessageLength);

  const readValidationMessages = (payload: unknown): string[] => {
    const record = readRecord(payload);
    if (!record) return [];
    const raw = Array.isArray(record.errors)
      ? record.errors
      : [record.error, record.message];
    return raw
      .filter((entry): entry is string => typeof entry === 'string')
      .map(sanitizeMessage)
      .filter((entry) => entry.length > 0)
      .slice(0, maxValidationMessages);
  };

  // Whether a refusal names the account's plan or one of its limits. A 429
  // rate limit has its own kind and is never counted here.
  const namesPlanLimit = (status: number, payload: unknown): boolean =>
    status !== 429 && readValidationMessages(payload).some((message) => planLimitPattern.test(message));

  const request = async (operation: string, {
    method,
    path,
    query,
    body,
    idempotencyKey,
    allowNotFound = false
  }: {
    method: 'GET' | 'POST' | 'PATCH' | 'DELETE';
    path: string;
    query?: Record<string, string | undefined>;
    body?: unknown;
    idempotencyKey?: string;
    allowNotFound?: boolean;
  }): Promise<{ notFound: true } | { notFound: false; payload: unknown }> => {
    const search = new URLSearchParams();
    for (const [name, value] of Object.entries(query ?? {})) {
      if (value !== undefined) search.set(name, value);
    }
    const queryString = search.toString();
    const url = `${root}${path}${queryString ? `?${queryString}` : ''}`;
    const headers: Record<string, string> = {
      Authorization: `Bearer ${key}`,
      Accept: 'application/json'
    };
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    if (idempotencyKey !== undefined) headers['Idempotency-Key'] = idempotencyKey;

    const controller = new AbortController();
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      controller.abort();
    }, Math.max(1, timeoutMs));

    let response: FetchResponse;
    let text: string;
    try {
      try {
        response = await fetchImpl(url, {
          method,
          headers,
          redirect: 'error',
          signal: controller.signal,
          ...(body !== undefined ? { body: JSON.stringify(body) } : {})
        });
        text = await response.text();
      } catch {
        // The underlying error is dropped on purpose: it can carry request
        // details. Only the kind of failure is kept.
        throw new PostProxyRequestError({ operation, kind: timedOut ? 'timeout' : 'network' });
      }
    } finally {
      clearTimeout(timer);
    }

    if (text.length > maxResponseCharacters) {
      throw new PostProxyApiError({ operation, status: response.status, kind: 'bad_response' });
    }

    let payload: unknown;
    let parsed = false;
    if (text.trim()) {
      try {
        payload = JSON.parse(text) as unknown;
        parsed = true;
      } catch {
        parsed = false;
      }
    }

    if (!response.ok) {
      const kind = classifyStatus(response.status);
      if (kind === 'not_found' && allowNotFound) {
        return { notFound: true };
      }
      throw new PostProxyApiError({
        operation,
        status: response.status,
        kind,
        ...(kind === 'rate_limited'
          ? { retryAfterMs: parseRetryAfterMs(response.headers.get('retry-after'), now()) }
          : {}),
        ...((kind === 'validation' || kind === 'conflict') && parsed ? { messages: readValidationMessages(payload) } : {}),
        ...(parsed && namesPlanLimit(response.status, payload) ? { limitReached: true } : {})
      });
    }

    if (text.trim() && !parsed) {
      throw new PostProxyApiError({ operation, status: response.status, kind: 'bad_response' });
    }

    return { notFound: false, payload };
  };

  const badResponse = (operation: string): PostProxyApiError =>
    new PostProxyApiError({ operation, kind: 'bad_response' });

  const parseProfileGroup = (operation: string, value: unknown): PostProxyProfileGroup => {
    const record = readRecord(value);
    const id = readString(record?.id);
    if (!record || !id) throw badResponse(operation);
    const name = readString(record.name);
    const profilesCount = readNonNegativeInteger(record.profiles_count);
    return {
      id,
      ...(name !== undefined ? { name } : {}),
      ...(profilesCount !== undefined ? { profilesCount } : {})
    };
  };

  const parseProfile = (operation: string, value: unknown): PostProxyProfile => {
    const record = readRecord(value);
    const id = readString(record?.id);
    const platform = readString(record?.platform);
    const status = readString(record?.status);
    if (!record || !id || !platform || !status) throw badResponse(operation);
    const name = readString(record.name);
    const profileGroupId = readString(record.profile_group_id);
    return {
      id,
      ...(name !== undefined ? { name } : {}),
      username: readNullableString(record.username),
      platformId: readNullableString(record.platform_id),
      status: profileStatuses.has(status as PostProxyProfileStatus)
        ? (status as PostProxyProfileStatus)
        : 'inactive',
      inactiveReason: readNullableString(record.inactive_reason),
      platform,
      ...(profileGroupId !== undefined ? { profileGroupId } : {}),
      expiresAt: readNullableString(record.expires_at),
      avatarUrl: readNullableString(record.avatar_url),
      platformUrl: readNullableString(record.platform_url),
      placementsSyncStatus: readNullableString(record.placements_sync_status)
    };
  };

  const parsePlacement = (operation: string, value: unknown): PostProxyPlacement => {
    const record = readRecord(value);
    const name = readString(record?.name);
    if (!record || !name || (record.id !== null && record.id !== undefined && !readString(record.id))) {
      throw badResponse(operation);
    }
    return { id: readNullableString(record.id), name, avatarUrl: readNullableString(record.avatar_url) };
  };

  const parseErrorDetails = (value: unknown): PostProxyErrorDetails | null => {
    const record = readRecord(value);
    if (!record) return null;
    return {
      platformErrorCode: readNullableString(record.platform_error_code),
      platformErrorSubcode: readNullableString(record.platform_error_subcode),
      platformErrorMessage: readNullableString(record.platform_error_message),
      postproxyNote: readNullableString(record.postproxy_note)
    };
  };

  const parsePost = (operation: string, value: unknown): PostProxyPost => {
    const record = readRecord(value);
    const id = readString(record?.id);
    if (!record || !id) throw badResponse(operation);
    if ((record.media !== undefined && !Array.isArray(record.media)) ||
        (record.platforms !== undefined && !Array.isArray(record.platforms)) ||
        (record.draft !== undefined && typeof record.draft !== 'boolean')) {
      throw badResponse(operation);
    }
    const media = ((record.media ?? []) as unknown[]).map((entry): PostProxyPostMedia => {
      const item = readRecord(entry);
      const mediaId = readString(item?.id);
      if (!item || !mediaId) throw badResponse(operation);
      const status = readString(item.status);
      return {
        id: mediaId,
        ...(status !== undefined ? { status } : {}),
        errorMessage: readNullableString(item.error_message),
        url: readNullableString(item.url)
      };
    });
    const platforms = ((record.platforms ?? []) as unknown[]).map((entry): PostProxyPostPlatform => {
      const item = readRecord(entry);
      const platform = readString(item?.platform);
      if (!item || !platform) throw badResponse(operation);
      const profileId = readString(item.profile_id);
      const status = readString(item.status);
      return {
        platform,
        ...(profileId !== undefined ? { profileId } : {}),
        ...(status !== undefined ? { status } : {}),
        error: readNullableString(item.error),
        errorDetails: parseErrorDetails(item.error_details),
        attemptedAt: readNullableString(item.attempted_at),
        permalink: readNullableString(item.permalink)
      };
    });
    const status = readString(record.status);
    const createdAt = readString(record.created_at);
    return {
      id,
      ...(status !== undefined ? { status } : {}),
      draft: record.draft === true,
      scheduledAt: readNullableString(record.scheduled_at),
      ...(createdAt !== undefined ? { createdAt } : {}),
      media,
      platforms
    };
  };

  const readPayload = (result: { notFound: true } | { notFound: false; payload: unknown }): unknown =>
    result.notFound ? undefined : result.payload;

  // A comment without an id is skipped, not the whole page: a page is only
  // read to find one comment. Only the fields below are read.
  const parseComment = (value: unknown, withReplies: boolean): PostProxyComment | undefined => {
    const record = readRecord(value);
    const id = readString(record?.id);
    if (!record || !id) return undefined;
    const status = readString(record.status);
    const pinned = readRecord(record.platform_data)?.pinned;
    const replies = withReplies && Array.isArray(record.replies)
      ? record.replies.flatMap((reply) => parseComment(reply, false) ?? [])
      : [];
    return {
      id,
      body: typeof record.body === 'string' ? record.body : null,
      ...(status !== undefined ? { status } : {}),
      ...(typeof pinned === 'boolean' ? { pinned } : {}),
      providerNote: readString(readRecord(record.error_details)?.postproxy_note) !== undefined,
      replies
    };
  };

  const readPositiveInteger = (value: number | undefined, name: string) => {
    if (value === undefined) return undefined;
    if (!Number.isInteger(value) || value < 1) throw new TypeError(`PostProxy ${name} must be a positive integer`);
    return String(value);
  };

  const readListItems = (operation: string, payload: unknown): unknown[] => {
    if (Array.isArray(payload)) return payload;
    const record = readRecord(payload);
    if (record && Array.isArray(record.data)) return record.data;
    throw badResponse(operation);
  };

  const isHttpsUrl = (value: string): boolean => {
    if (value.includes('\\')) return false;
    try {
      const url = new URL(value);
      return url.protocol === 'https:' && Boolean(url.hostname) && !url.username && !url.password;
    } catch {
      return false;
    }
  };

  const buildPostBody = (input: PostProxyUpdatePostInput) => {
    const post: Record<string, unknown> = {};
    if (input.body !== undefined) post.body = input.body;
    if (input.scheduledAt !== undefined) post.scheduled_at = input.scheduledAt;
    if (input.draft !== undefined) post.draft = input.draft;
    return {
      ...(Object.keys(post).length > 0 ? { post } : {}),
      ...(input.profileIds !== undefined ? { profiles: [...input.profileIds] } : {}),
      ...(input.mediaUrls !== undefined ? { media: [...input.mediaUrls] } : {}),
      ...(input.platforms !== undefined ? { platforms: input.platforms } : {})
    };
  };

  const deleteResource = async (operation: string, path: string, groupId?: string): Promise<PostProxyDeleteResult> => {
    const result = await request(operation, {
      method: 'DELETE',
      path,
      query: { profile_group_id: groupId?.trim() || undefined },
      allowNotFound: true
    });
    return result.notFound ? 'not_found' : 'deleted';
  };

  return {
    createProfileGroup: async ({ name, idempotencyKey }) => {
      const operation = 'createProfileGroup';
      const groupName = typeof name === 'string' ? name.trim() : '';
      if (!groupName) throw new TypeError('PostProxy profile group name is required');
      const result = await request(operation, {
        method: 'POST',
        path: '/api/profile_groups',
        body: { profile_group: { name: groupName } },
        idempotencyKey: requireIdempotencyKey(idempotencyKey)
      });
      return parseProfileGroup(operation, readPayload(result));
    },
    getProfileGroup: async (id) => {
      const operation = 'getProfileGroup';
      const result = await request(operation, { method: 'GET', path: `/api/profile_groups/${requirePathId(id)}` });
      return parseProfileGroup(operation, readPayload(result));
    },
    deleteProfileGroup: async (id) =>
      deleteResource('deleteProfileGroup', `/api/profile_groups/${requirePathId(id)}`),
    initializeConnection: async ({ groupId, platform, redirectUrl, refreshConnection, onboarding, idempotencyKey }) => {
      const operation = 'initializeConnection';
      if (!postProxyPlatforms.includes(platform)) {
        throw new TypeError('Unsupported PostProxy platform');
      }
      if (typeof redirectUrl !== 'string' || !redirectUrl.trim()) {
        throw new TypeError('PostProxy redirect URL is required');
      }
      if (onboarding !== undefined && onboarding !== 'instagram' && onboarding !== 'facebook') {
        throw new TypeError('Unsupported PostProxy onboarding option');
      }
      const result = await request(operation, {
        method: 'POST',
        path: `/api/profile_groups/${requirePathId(groupId)}/initialize_connection`,
        body: {
          platform,
          redirect_url: redirectUrl.trim(),
          ...(refreshConnection !== undefined ? { refresh_connection: refreshConnection } : {}),
          ...(onboarding !== undefined ? { onboarding } : {})
        },
        ...(idempotencyKey !== undefined ? { idempotencyKey: requireIdempotencyKey(idempotencyKey) } : {})
      });
      const url = readString(readRecord(readPayload(result))?.url);
      if (!url || !isHttpsUrl(url)) throw badResponse(operation);
      return { url };
    },
    listProfiles: async ({ groupId }) => {
      const operation = 'listProfiles';
      const group = requireId(groupId);
      const profiles: PostProxyProfile[] = [];
      const seen = new Set<string>();
      for (let page = 1; page <= maxListPages; page += 1) {
        const payload = readPayload(await request(operation, {
          method: 'GET',
          path: '/api/profiles',
          query: { profile_group_id: group, ...(page > 1 ? { page: String(page) } : {}) }
        }));
        const items = readListItems(operation, payload);
        for (const item of items) {
          const profile = parseProfile(operation, item);
          if (seen.has(profile.id)) throw badResponse(operation);
          seen.add(profile.id);
          profiles.push(profile);
        }
        // The list is not documented as paginated. Follow pages only when the
        // response carries the PaginatedCollection fields and reports more.
        const record = readRecord(payload);
        const total = readNonNegativeInteger(record?.total);
        if (total === undefined || profiles.length >= total) {
          return profiles;
        }
        if (items.length === 0) throw badResponse(operation);
      }
      throw badResponse(operation);
    },
    getProfile: async (id) => {
      const operation = 'getProfile';
      const result = await request(operation, { method: 'GET', path: `/api/profiles/${requirePathId(id)}` });
      return parseProfile(operation, readPayload(result));
    },
    deleteProfile: async (id) => deleteResource('deleteProfile', `/api/profiles/${requirePathId(id)}`),
    listPlacements: async (profileId) => {
      const operation = 'listPlacements';
      const result = await request(operation, {
        method: 'GET',
        path: `/api/profiles/${requirePathId(profileId)}/placements`
      });
      return readListItems(operation, readPayload(result)).map((item) => parsePlacement(operation, item));
    },
    createPost: async (input) => {
      const operation = 'createPost';
      const idempotencyKey = requireIdempotencyKey(input.idempotencyKey);
      if (!Array.isArray(input.profileIds) || input.profileIds.length === 0) {
        throw new TypeError('PostProxy post needs at least one profile');
      }
      const result = await request(operation, {
        method: 'POST',
        path: '/api/posts',
        idempotencyKey,
        body: {
          post: {
            body: input.body,
            ...(input.scheduledAt !== undefined ? { scheduled_at: input.scheduledAt } : {}),
            ...(input.draft !== undefined ? { draft: input.draft } : {})
          },
          profiles: [...input.profileIds],
          media: [...(input.mediaUrls ?? [])],
          ...(input.platforms !== undefined ? { platforms: input.platforms } : {}),
          profile_group_id: requireId(input.groupId)
        }
      });
      return parsePost(operation, readPayload(result));
    },
    getPost: async (id, options = {}) => {
      const operation = 'getPost';
      const result = await request(operation, {
        method: 'GET',
        path: `/api/posts/${requirePathId(id)}`,
        query: { profile_group_id: options.groupId?.trim() || undefined }
      });
      return parsePost(operation, readPayload(result));
    },
    updatePost: async (id, input, options = {}) => {
      const operation = 'updatePost';
      const result = await request(operation, {
        method: 'PATCH',
        path: `/api/posts/${requirePathId(id)}`,
        query: { profile_group_id: options.groupId?.trim() || undefined },
        body: buildPostBody(input),
        ...(options.idempotencyKey !== undefined
          ? { idempotencyKey: requireIdempotencyKey(options.idempotencyKey) }
          : {})
      });
      return parsePost(operation, readPayload(result));
    },
    // Never sends delete_on_platform: removing a post from PostProxy must not
    // delete anything that is already live on the social platform.
    deletePost: async (id, options = {}) =>
      deleteResource('deletePost', `/api/posts/${requirePathId(id)}`, options.groupId),
    getPostStats: async ({ postIds }) => {
      const operation = 'getPostStats';
      const ids = Array.isArray(postIds) ? [...new Set(postIds.map(requireId))] : [];
      if (ids.length === 0 || ids.length > maxPostProxyStatsPostIds) {
        throw new TypeError(`PostProxy post stats need 1-${maxPostProxyStatsPostIds} post ids`);
      }
      if (ids.some((id) => id.includes(','))) throw new TypeError('PostProxy post id cannot contain a comma');
      const result = await request(operation, {
        method: 'GET',
        path: '/api/posts/stats',
        query: { post_ids: ids.join(',') }
      });
      const stats = parsePostProxyPostStats(readPayload(result));
      if (!stats) throw badResponse(operation);
      return stats;
    },
    listPostComments: async ({ postId, profileId, page, perPage, from }) => {
      const operation = 'listPostComments';
      if (from !== undefined && Number.isNaN(Date.parse(from))) throw new TypeError('PostProxy from must be a time');
      const result = await request(operation, {
        method: 'GET',
        path: `/api/posts/${requirePathId(postId)}/comments`,
        query: {
          profile_id: requireId(profileId),
          page: readPositiveInteger(page, 'page'),
          per_page: readPositiveInteger(perPage, 'per_page'),
          from: from === undefined ? undefined : new Date(from).toISOString()
        }
      });
      const payload = readPayload(result);
      const record = readRecord(payload);
      const comments = readListItems(operation, payload).flatMap((item) => parseComment(item, true) ?? []);
      const total = readNonNegativeInteger(record?.total);
      const currentPage = readNonNegativeInteger(record?.page);
      const pageSize = readNonNegativeInteger(record?.per_page);
      return {
        comments,
        ...(total !== undefined ? { total } : {}),
        ...(currentPage !== undefined ? { page: currentPage } : {}),
        ...(pageSize !== undefined ? { perPage: pageSize } : {})
      };
    },
    pinComment: async ({ postId, commentId, profileId }) => {
      const operation = 'pinComment';
      const result = await request(operation, {
        method: 'POST',
        path: `/api/posts/${requirePathId(postId)}/comments/${requirePathId(commentId)}/pin`,
        query: { profile_id: requireId(profileId) }
      });
      return { accepted: readRecord(readPayload(result))?.accepted !== false };
    }
  };
};
