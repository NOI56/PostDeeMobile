import { describe, expect, it, vi } from 'vitest';

import {
  TikTokApiError,
  TikTokRequestError,
  createTikTokClient,
  planTikTokFileUpload,
  type TikTokFetch
} from './tikTokClient.js';

const clientKey = 'sbaw_CLIENT_KEY';
const clientSecret = 'SECRET_client_value_123';
const redirectUri = 'https://postdee.link/social-connections/tiktok/callback';
const accessToken = 'act.ACCESS_TOKEN_SECRET';
const refreshToken = 'rft.REFRESH_TOKEN_SECRET';
const now = Date.parse('2026-11-26T05:00:00.000Z');
const mb = 1024 * 1024;

type Reply = { status?: number; body?: unknown; headers?: Record<string, string> };

const reply = ({ status = 200, body, headers = {} }: Reply) => ({
  ok: status >= 200 && status < 300,
  status,
  headers: { get: (name: string) => headers[name.toLowerCase()] ?? null },
  text: async () => (body === undefined ? '' : typeof body === 'string' ? body : JSON.stringify(body))
});

const ok = (data: unknown) => ({ body: { data, error: { code: 'ok', message: '', log_id: 'log-1' } } });
const apiError = (status: number, code: string, message = 'details') =>
  ({ status, body: { data: {}, error: { code, message, log_id: 'log-2' } } });

const setup = (...replies: Reply[]) => {
  const fetchImpl = vi.fn<TikTokFetch>();
  for (const next of replies) fetchImpl.mockResolvedValueOnce(reply(next));
  const client = createTikTokClient({
    clientKey, clientSecret, redirectUri, fetchImpl, now: () => now,
    apiBaseUrl: 'https://open.tiktokapis.test/', authBaseUrl: 'https://www.tiktok.test'
  });
  const call = (index = 0) => {
    const [url, init] = fetchImpl.mock.calls[index]!;
    const parsed = new URL(url);
    const headers = init.headers as Record<string, string>;
    const rawBody = init.body as string | undefined;
    return {
      url,
      method: init.method,
      redirect: init.redirect,
      path: parsed.pathname,
      query: Object.fromEntries(parsed.searchParams.entries()),
      headers,
      form: rawBody !== undefined && headers['Content-Type']?.startsWith('application/x-www-form-urlencoded')
        ? Object.fromEntries(new URLSearchParams(rawBody).entries())
        : undefined,
      json: rawBody !== undefined && headers['Content-Type']?.startsWith('application/json')
        ? JSON.parse(rawBody) as unknown
        : undefined
    };
  };
  return { client, fetchImpl, call };
};

const tokenReply = {
  body: {
    access_token: accessToken,
    expires_in: 7200,
    open_id: 'open-id-1',
    refresh_expires_in: 15_552_000,
    refresh_token: refreshToken,
    scope: 'user.info.basic,video.publish,video.upload',
    token_type: 'Bearer'
  }
};

const creatorInfo = {
  creator_avatar_url: 'https://p16.tiktokcdn.test/avatar.jpeg',
  creator_username: 'postdee_test',
  creator_nickname: 'PostDee Test',
  privacy_level_options: ['SELF_ONLY', 'MUTUAL_FOLLOW_FRIENDS', 'FOLLOWER_OF_CREATOR'],
  comment_disabled: false,
  duet_disabled: true,
  stitch_disabled: false,
  max_video_post_duration_sec: 600
};

const postInfo = {
  title: 'Hello #postdee',
  privacyLevel: 'SELF_ONLY' as const,
  disableComment: true,
  disableDuet: false,
  disableStitch: true,
  brandContentToggle: false,
  brandOrganicToggle: true,
  isAigc: false
};

const expectNoSecrets = (error: unknown) => {
  const text = `${String((error as Error).message)} ${JSON.stringify(error)}`;
  for (const secret of [clientSecret, accessToken, refreshToken, 'the-code']) {
    expect(text).not.toContain(secret);
  }
};

describe('TikTok client', () => {
  it('builds the Login Kit authorize URL with the registered redirect URI', () => {
    const { client, fetchImpl } = setup();
    const url = new URL(client.buildAuthorizeUrl({
      state: 'state-token',
      scopes: ['user.info.basic', 'video.publish', 'video.upload']
    }));
    expect(url.origin + url.pathname).toBe('https://www.tiktok.test/v2/auth/authorize/');
    expect(Object.fromEntries(url.searchParams.entries())).toEqual({
      client_key: clientKey,
      scope: 'user.info.basic,video.publish,video.upload',
      response_type: 'code',
      redirect_uri: redirectUri,
      state: 'state-token'
    });
    expect(fetchImpl).not.toHaveBeenCalled();
    expect(() => client.buildAuthorizeUrl({ state: '', scopes: ['user.info.basic'] })).toThrow(TypeError);
    expect(() => client.buildAuthorizeUrl({ state: 's', scopes: [] })).toThrow(TypeError);
  });

  it('adds the PKCE challenge when one is given', () => {
    const { client } = setup();
    const url = new URL(client.buildAuthorizeUrl({ state: 's', scopes: ['user.info.basic'], codeChallenge: 'abc' }));
    expect(url.searchParams.get('code_challenge')).toBe('abc');
    expect(url.searchParams.get('code_challenge_method')).toBe('S256');
  });

  it('exchanges an authorization code for a token set with absolute expiry times', async () => {
    const { client, call } = setup(tokenReply);
    await expect(client.exchangeCode({ code: 'the-code', codeVerifier: 'verifier' })).resolves.toEqual({
      accessToken,
      accessExpiresAt: new Date(now + 7200 * 1000),
      refreshToken,
      refreshExpiresAt: new Date(now + 15_552_000 * 1000),
      openId: 'open-id-1',
      scopes: ['user.info.basic', 'video.publish', 'video.upload']
    });
    const request = call();
    expect(request.method).toBe('POST');
    expect(request.redirect).toBe('error');
    expect(request.url).toBe('https://open.tiktokapis.test/v2/oauth/token/');
    expect(request.form).toEqual({
      client_key: clientKey,
      client_secret: clientSecret,
      code: 'the-code',
      grant_type: 'authorization_code',
      redirect_uri: redirectUri,
      code_verifier: 'verifier'
    });
  });

  it('refreshes a token and returns the rotated refresh token', async () => {
    const { client, call } = setup({ body: { ...tokenReply.body, refresh_token: 'rft.NEW' } });
    const tokens = await client.refreshAccessToken(refreshToken);
    expect(tokens.refreshToken).toBe('rft.NEW');
    expect(call().form).toEqual({
      client_key: clientKey,
      client_secret: clientSecret,
      grant_type: 'refresh_token',
      refresh_token: refreshToken
    });
  });

  it('reports a refused grant as an auth error that needs a reconnect, without secrets', async () => {
    const { client } = setup({ status: 400, body: { error: 'invalid_grant', error_description: `bad ${refreshToken}`, log_id: 'l' } });
    const error = await client.refreshAccessToken(refreshToken).catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(TikTokApiError);
    expect(error).toMatchObject({ kind: 'auth', code: 'invalid_grant', retryable: false });
    expectNoSecrets(error);
  });

  it('treats an OAuth error inside a 200 answer as an error', async () => {
    const { client } = setup({ body: { error: 'invalid_client', error_description: 'x', log_id: 'l' } });
    await expect(client.exchangeCode({ code: 'the-code' }))
      .rejects.toMatchObject({ kind: 'client', code: 'invalid_client', retryable: false });
  });

  it('rejects a token answer without the fields PostDee needs', async () => {
    const { client } = setup({ body: { ...tokenReply.body, refresh_token: '' } });
    await expect(client.exchangeCode({ code: 'the-code' })).rejects.toMatchObject({ kind: 'bad_response' });
  });

  it('revokes an access token and accepts an empty answer', async () => {
    const { client, call } = setup({ body: '' });
    await expect(client.revokeAccessToken(accessToken)).resolves.toBeUndefined();
    expect(call().url).toBe('https://open.tiktokapis.test/v2/oauth/revoke/');
    expect(call().form).toEqual({ client_key: clientKey, client_secret: clientSecret, token: accessToken });
  });

  it('reads the basic profile with the bearer token', async () => {
    const { client, call } = setup(ok({ user: { open_id: 'open-id-1', display_name: 'Mina', avatar_url: 'https://p16.tiktokcdn.test/a.jpeg' } }));
    await expect(client.getUserInfo(accessToken)).resolves.toEqual({
      openId: 'open-id-1', displayName: 'Mina', avatarUrl: 'https://p16.tiktokcdn.test/a.jpeg'
    });
    expect(call().method).toBe('GET');
    expect(call().path).toBe('/v2/user/info/');
    expect(call().query).toEqual({ fields: 'open_id,avatar_url,display_name' });
    expect(call().headers.Authorization).toBe(`Bearer ${accessToken}`);
  });

  it('queries creator info into the shape the settings sheet already uses', async () => {
    const { client, call } = setup(ok(creatorInfo));
    await expect(client.queryCreatorInfo(accessToken)).resolves.toEqual({
      creatorAvatarUrl: 'https://p16.tiktokcdn.test/avatar.jpeg',
      creatorUsername: 'postdee_test',
      creatorNickname: 'PostDee Test',
      privacyLevelOptions: ['SELF_ONLY', 'MUTUAL_FOLLOW_FRIENDS', 'FOLLOWER_OF_CREATOR'],
      commentDisabled: false,
      duetDisabled: true,
      stitchDisabled: false,
      maxVideoPostDurationSec: 600
    });
    expect(call().method).toBe('POST');
    expect(call().path).toBe('/v2/post/publish/creator_info/query/');
    expect(call().headers['Content-Type']).toBe('application/json; charset=UTF-8');
  });

  it.each([
    ['an unknown privacy level', { privacy_level_options: ['EVERYONE'] }],
    ['no privacy levels', { privacy_level_options: [] }],
    ['a missing nickname', { creator_nickname: '' }],
    ['a non-https avatar', { creator_avatar_url: 'http://p16.tiktokcdn.test/a.jpeg' }],
    ['a bad duration', { max_video_post_duration_sec: 0 }],
    ['a non-boolean toggle', { comment_disabled: 'no' }]
  ])('rejects creator info with %s', async (_label, change) => {
    const { client } = setup(ok({ ...creatorInfo, ...change }));
    await expect(client.queryCreatorInfo(accessToken)).rejects.toMatchObject({ kind: 'bad_response' });
  });

  it('starts a Direct Post pulled from a URL', async () => {
    const { client, call } = setup(ok({ publish_id: 'v_pub_url~v2.123' }));
    await expect(client.initDirectPost({
      accessToken,
      postInfo: { ...postInfo, videoCoverTimestampMs: 1500 },
      source: { kind: 'PULL_FROM_URL', videoUrl: 'https://postdee.link/m/token' }
    })).resolves.toEqual({ publishId: 'v_pub_url~v2.123', uploadUrl: null });
    expect(call().path).toBe('/v2/post/publish/video/init/');
    expect(call().json).toEqual({
      post_info: {
        title: 'Hello #postdee',
        privacy_level: 'SELF_ONLY',
        disable_comment: true,
        disable_duet: false,
        disable_stitch: true,
        brand_content_toggle: false,
        brand_organic_toggle: true,
        is_aigc: false,
        video_cover_timestamp_ms: 1500
      },
      source_info: { source: 'PULL_FROM_URL', video_url: 'https://postdee.link/m/token' }
    });
  });

  it('starts a Direct Post by file upload and returns the upload URL', async () => {
    const { client, call } = setup(ok({ publish_id: 'v_pub_file~v2.1', upload_url: 'https://open-upload.tiktokapis.test/video/?upload_id=1' }));
    const plan = planTikTokFileUpload(30 * mb);
    await expect(client.initDirectPost({ accessToken, postInfo, source: { kind: 'FILE_UPLOAD', ...plan } }))
      .resolves.toEqual({ publishId: 'v_pub_file~v2.1', uploadUrl: 'https://open-upload.tiktokapis.test/video/?upload_id=1' });
    expect((call().json as { source_info: unknown }).source_info).toEqual({
      source: 'FILE_UPLOAD', video_size: 30 * mb, chunk_size: plan.chunkSize, total_chunk_count: plan.totalChunkCount
    });
  });

  it('requires an upload URL for a file upload answer', async () => {
    const { client } = setup(ok({ publish_id: 'v_pub_file~v2.1' }));
    await expect(client.initDirectPost({ accessToken, postInfo, source: { kind: 'FILE_UPLOAD', ...planTikTokFileUpload(mb) } }))
      .rejects.toMatchObject({ kind: 'bad_response' });
  });

  it('refuses a caption longer than TikTok allows and a non-https pull URL before calling TikTok', async () => {
    const { client, fetchImpl } = setup();
    await expect(client.initDirectPost({
      accessToken, postInfo: { ...postInfo, title: 'a'.repeat(2201) },
      source: { kind: 'PULL_FROM_URL', videoUrl: 'https://postdee.link/m/token' }
    })).rejects.toThrow(TypeError);
    await expect(client.initDirectPost({
      accessToken, postInfo, source: { kind: 'PULL_FROM_URL', videoUrl: 'http://postdee.link/m/token' }
    })).rejects.toThrow(TypeError);
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it('sends an inbox draft with only the source', async () => {
    const { client, call } = setup(ok({ publish_id: 'v_inbox_url~v2.9' }));
    await expect(client.initInboxUpload({ accessToken, source: { kind: 'PULL_FROM_URL', videoUrl: 'https://postdee.link/m/t' } }))
      .resolves.toEqual({ publishId: 'v_inbox_url~v2.9', uploadUrl: null });
    expect(call().path).toBe('/v2/post/publish/inbox/video/init/');
    expect(call().json).toEqual({ source_info: { source: 'PULL_FROM_URL', video_url: 'https://postdee.link/m/t' } });
  });

  it('reads a publish status and keeps 64-bit post ids exact', async () => {
    const raw = '{"data":{"status":"PUBLISH_COMPLETE","publicaly_available_post_id":[7711223900419460360],' +
      '"uploaded_bytes":0,"downloaded_bytes":1048576},"error":{"code":"ok","message":"","log_id":"l"}}';
    const { client, call } = setup({ body: raw });
    await expect(client.fetchPublishStatus({ accessToken, publishId: 'v_pub_url~v2.123' })).resolves.toEqual({
      status: 'PUBLISH_COMPLETE', failReason: null, publicPostIds: ['7711223900419460360']
    });
    expect(call().path).toBe('/v2/post/publish/status/fetch/');
    expect(call().json).toEqual({ publish_id: 'v_pub_url~v2.123' });
  });

  it('reads a failed status with its reason and maps unknown statuses to UNKNOWN', async () => {
    const { client } = setup(
      ok({ status: 'FAILED', fail_reason: 'duration_check_failed' }),
      ok({ status: 'SOMETHING_NEW' })
    );
    await expect(client.fetchPublishStatus({ accessToken, publishId: 'p1' }))
      .resolves.toEqual({ status: 'FAILED', failReason: 'duration_check_failed', publicPostIds: [] });
    await expect(client.fetchPublishStatus({ accessToken, publishId: 'p1' }))
      .resolves.toMatchObject({ status: 'UNKNOWN' });
  });

  it.each([
    [401, 'access_token_invalid', 'auth', false],
    [401, 'scope_not_authorized', 'scope', false],
    [429, 'rate_limit_exceeded', 'rate_limited', true],
    [403, 'spam_risk_too_many_posts', 'refused', false],
    [403, 'unaudited_client_can_only_post_to_private_accounts', 'refused', false],
    [403, 'url_ownership_unverified', 'refused', false],
    [400, 'privacy_level_option_mismatch', 'validation', false],
    [400, 'invalid_params', 'validation', false],
    [500, 'internal_error', 'unavailable', true],
    [503, 'whatever', 'unavailable', true]
  ] as const)('classifies %i %s as %s', async (status, code, kind, retryable) => {
    const { client } = setup(apiError(status, code, `msg ${accessToken}`));
    const error = await client.queryCreatorInfo(accessToken).catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(TikTokApiError);
    expect(error).toMatchObject({ status, code, kind, retryable });
    expectNoSecrets(error);
  });

  it('keeps the Retry-After hint on rate limits', async () => {
    const { client } = setup({ ...apiError(429, 'rate_limit_exceeded'), headers: { 'retry-after': '30' } });
    await expect(client.queryCreatorInfo(accessToken)).rejects.toMatchObject({ retryAfterMs: 30_000 });
  });

  it('treats a non-ok error code inside a 200 answer as an error', async () => {
    const { client } = setup({ body: { data: {}, error: { code: 'access_token_invalid', message: '', log_id: 'l' } } });
    await expect(client.queryCreatorInfo(accessToken)).rejects.toMatchObject({ kind: 'auth' });
  });

  it('reports a network failure and a timeout without details', async () => {
    const fetchImpl = vi.fn<TikTokFetch>().mockRejectedValueOnce(new Error(`boom ${accessToken}`));
    const client = createTikTokClient({ clientKey, clientSecret, redirectUri, fetchImpl });
    const error = await client.queryCreatorInfo(accessToken).catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(TikTokRequestError);
    expect(error).toMatchObject({ kind: 'network', retryable: true });
    expectNoSecrets(error);

    const hanging = vi.fn<TikTokFetch>((_url, init) => new Promise((_resolve, reject) => {
      init.signal?.addEventListener('abort', () => reject(new Error('aborted')));
    }));
    const slow = createTikTokClient({ clientKey, clientSecret, redirectUri, fetchImpl: hanging, timeoutMs: 5 });
    await expect(slow.queryCreatorInfo(accessToken)).rejects.toMatchObject({ kind: 'timeout' });
  });

  it('rejects an unparsable success answer', async () => {
    const { client } = setup({ body: '<html>' });
    await expect(client.queryCreatorInfo(accessToken)).rejects.toMatchObject({ kind: 'bad_response' });
  });

  it('needs the app credentials', () => {
    expect(() => createTikTokClient({ clientKey: ' ', clientSecret, redirectUri })).toThrow('TikTok client key is required');
    expect(() => createTikTokClient({ clientKey, clientSecret: '', redirectUri })).toThrow('TikTok client secret is required');
  });
});

describe('planTikTokFileUpload', () => {
  it('sends files under 5 MB as one chunk', () => {
    expect(planTikTokFileUpload(3 * mb)).toEqual({ videoSize: 3 * mb, chunkSize: 3 * mb, totalChunkCount: 1 });
  });

  it('uses 10 MB chunks with the remainder in the last chunk', () => {
    const size = 95 * mb + 123;
    const plan = planTikTokFileUpload(size);
    expect(plan).toEqual({ videoSize: size, chunkSize: 10 * mb, totalChunkCount: 9 });
    const lastChunk = size - plan.chunkSize * (plan.totalChunkCount - 1);
    expect(lastChunk).toBeLessThanOrEqual(128 * mb);
    expect(lastChunk).toBeGreaterThanOrEqual(5 * mb);
  });

  it('keeps a 5-10 MB file in one chunk', () => {
    expect(planTikTokFileUpload(7 * mb)).toEqual({ videoSize: 7 * mb, chunkSize: 7 * mb, totalChunkCount: 1 });
  });

  it('rejects empty and oversized files', () => {
    expect(() => planTikTokFileUpload(0)).toThrow(RangeError);
    expect(() => planTikTokFileUpload(4 * 1024 * mb + 1)).toThrow(RangeError);
  });
});

describe('TikTok chunk upload', () => {
  const uploadUrl = 'https://open-upload.tiktokapis.test/video/?upload_id=UPLOAD_SECRET&upload_token=TOKEN_SECRET';

  it('PUTs one chunk with its range headers and reads 206 / 201', async () => {
    const { client, fetchImpl } = setup({ status: 206 }, { status: 201 });
    await expect(client.uploadChunk({ uploadUrl, chunk: new Uint8Array(10), firstByte: 0, totalBytes: 15 }))
      .resolves.toEqual({ complete: false });
    await expect(client.uploadChunk({ uploadUrl, chunk: new Uint8Array(5), firstByte: 10, totalBytes: 15 }))
      .resolves.toEqual({ complete: true });
    const [url, init] = fetchImpl.mock.calls[0]!;
    expect(url).toBe(uploadUrl);
    expect(init).toMatchObject({
      method: 'PUT', redirect: 'error',
      headers: { 'Content-Type': 'video/mp4', 'Content-Length': '10', 'Content-Range': 'bytes 0-9/15' }
    });
    expect(init.body).toBeInstanceOf(Uint8Array);
    expect(fetchImpl.mock.calls[1]![1].headers).toMatchObject({ 'Content-Range': 'bytes 10-14/15' });
  });

  it('maps failures to kinds without the signed upload URL', async () => {
    const { client } = setup({ status: 403 }, { status: 503 }, { status: 429, headers: { 'retry-after': '30' } }, { status: 400 });
    const chunk = new Uint8Array(4);
    const errors = [];
    for (let index = 0; index < 4; index += 1) {
      errors.push(await client.uploadChunk({ uploadUrl, chunk, firstByte: 0, totalBytes: 4 }).catch((error: unknown) => error));
    }
    expect(errors.map((error) => (error as TikTokApiError).kind)).toEqual(['refused', 'unavailable', 'rate_limited', 'validation']);
    expect((errors[0] as TikTokApiError).code).toBe('upload_url_refused');
    expect((errors[2] as TikTokApiError).retryAfterMs).toBe(30_000);
    for (const error of errors) expect(String(error)).not.toMatch(/SECRET/);
  });

  it('refuses a plain-http URL or a chunk outside the file before sending', async () => {
    const { client, fetchImpl } = setup();
    await expect(client.uploadChunk({ uploadUrl: 'http://upload.test/x', chunk: new Uint8Array(1), firstByte: 0, totalBytes: 1 }))
      .rejects.toThrow(TypeError);
    await expect(client.uploadChunk({ uploadUrl, chunk: new Uint8Array(4), firstByte: 2, totalBytes: 4 }))
      .rejects.toThrow(RangeError);
    expect(fetchImpl).not.toHaveBeenCalled();
  });
});
