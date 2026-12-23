import { describe, expect, it, vi } from 'vitest';

import {
  PostProxyApiError,
  PostProxyRequestError,
  createPostProxyClient,
  isPostProxyForbidden,
  isPostProxyKeyRefused,
  parseRetryAfterMs,
  type PostProxyFetch
} from './postProxyClient.js';

const apiKey = 'pp_live_SECRET_KEY_123';
const baseUrl = 'https://api.postproxy.test';

type Reply = { status?: number; body?: unknown; headers?: Record<string, string> };

const reply = ({ status = 200, body, headers = {} }: Reply) => ({
  ok: status >= 200 && status < 300,
  status,
  headers: { get: (name: string) => headers[name.toLowerCase()] ?? null },
  text: async () => (body === undefined ? '' : typeof body === 'string' ? body : JSON.stringify(body))
});

const setup = (...replies: Reply[]) => {
  const fetchImpl = vi.fn<PostProxyFetch>();
  for (const next of replies) fetchImpl.mockResolvedValueOnce(reply(next));
  const client = createPostProxyClient({ apiKey, baseUrl: `${baseUrl}/`, fetchImpl });
  const call = (index = 0) => {
    const [url, init] = fetchImpl.mock.calls[index]!;
    const parsed = new URL(url);
    return {
      url,
      method: init.method,
      path: parsed.pathname,
      query: Object.fromEntries(parsed.searchParams.entries()),
      headers: init.headers as Record<string, string>,
      body: init.body === undefined ? undefined : JSON.parse(init.body as string)
    };
  };
  return { client, fetchImpl, call };
};

const profilePayload = {
  id: 'prof_1',
  name: 'Seller Shop',
  username: 'seller',
  platform_id: '12345',
  status: 'active',
  inactive_reason: null,
  platform: 'tiktok',
  profile_group_id: 'grp_1',
  expires_at: null,
  post_count: 3,
  avatar_url: 'https://cdn.postproxy.test/a.png',
  platform_url: 'https://www.tiktok.com/@seller',
  placements_sync_status: null
};

const postPayload = {
  id: 'post_1',
  body: 'Hello',
  status: 'scheduled',
  draft: false,
  scheduled_at: '2026-11-23T03:00:00.000Z',
  created_at: '2026-11-22T03:00:00.000Z',
  media: [{ id: 'med_1', status: 'processed', error_message: null, url: 'https://cdn.postproxy.test/v.mp4' }],
  platforms: [{
    platform: 'tiktok',
    profile_id: 'prof_1',
    status: 'failed',
    error: 'Video too short',
    error_details: {
      platform_error_code: '4001',
      platform_error_subcode: null,
      platform_error_message: 'duration',
      postproxy_note: 'Use 3 s or longer'
    },
    attempted_at: '2026-11-23T03:00:05.000Z',
    permalink: null
  }]
};

const expectApiError = async (promise: Promise<unknown>, expected: Partial<PostProxyApiError>) => {
  const error = await promise.then(() => undefined, (caught: unknown) => caught);
  expect(error).toBeInstanceOf(PostProxyApiError);
  expect(error).toMatchObject(expected);
  return error as PostProxyApiError;
};

describe('createPostProxyClient', () => {
  it('requires an API key', () => {
    expect(() => createPostProxyClient({ apiKey: ' ', baseUrl })).toThrow('PostProxy API key is required');
  });

  describe('profile groups', () => {
    it('creates a group with a Bearer key, JSON body and idempotency key', async () => {
      const { client, call } = setup({ status: 201, body: { id: 'grp_1', name: 'PostDee user v3-abc-s1', profiles_count: 0 } });

      await expect(client.createProfileGroup({ name: ' PostDee user v3-abc-s1 ', idempotencyKey: 'group-key-1' }))
        .resolves.toEqual({ id: 'grp_1', name: 'PostDee user v3-abc-s1', profilesCount: 0 });

      const request = call();
      expect(request.method).toBe('POST');
      expect(request.url).toBe(`${baseUrl}/api/profile_groups`);
      expect(request.headers).toMatchObject({
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
        'Idempotency-Key': 'group-key-1'
      });
      expect(request.body).toEqual({ profile_group: { name: 'PostDee user v3-abc-s1' } });
    });

    it('rejects a missing idempotency key before calling PostProxy', async () => {
      const { client, fetchImpl } = setup();
      await expect(client.createProfileGroup({ name: 'x', idempotencyKey: '' })).rejects.toThrow(TypeError);
      await expect(client.createProfileGroup({ name: 'x', idempotencyKey: 'k'.repeat(256) })).rejects.toThrow(TypeError);
      expect(fetchImpl).not.toHaveBeenCalled();
    });

    it('reads a group with an encoded id and no request body', async () => {
      const { client, call } = setup({ body: { id: 'grp/1' } });
      await expect(client.getProfileGroup('grp/1')).resolves.toEqual({ id: 'grp/1' });
      expect(call().path).toBe('/api/profile_groups/grp%2F1');
      expect(call().method).toBe('GET');
      expect(call().body).toBeUndefined();
      expect(call().headers['Content-Type']).toBeUndefined();
      expect(call().headers['Idempotency-Key']).toBeUndefined();
    });

    it('reports deleted and not_found for group deletion', async () => {
      const { client, call } = setup({ body: { deleted: true } }, { status: 404, body: { error: 'Not found' } });
      await expect(client.deleteProfileGroup('grp_1')).resolves.toBe('deleted');
      await expect(client.deleteProfileGroup('grp_1')).resolves.toBe('not_found');
      expect(call().method).toBe('DELETE');
      expect(call().path).toBe('/api/profile_groups/grp_1');
    });
  });

  describe('initializeConnection', () => {
    it('posts the platform, return URL and options and returns the https URL', async () => {
      const { client, call } = setup({ body: { url: 'https://app.postproxy.dev/connect/abc', success: true } });

      await expect(client.initializeConnection({
        groupId: 'grp_1',
        platform: 'instagram',
        redirectUrl: 'https://api.postdee.test/social-connections/postproxy/return?a=1',
        refreshConnection: true,
        onboarding: 'facebook',
        idempotencyKey: 'connect-1'
      })).resolves.toEqual({ url: 'https://app.postproxy.dev/connect/abc' });

      expect(call().path).toBe('/api/profile_groups/grp_1/initialize_connection');
      expect(call().headers['Idempotency-Key']).toBe('connect-1');
      expect(call().body).toEqual({
        platform: 'instagram',
        redirect_url: 'https://api.postdee.test/social-connections/postproxy/return?a=1',
        refresh_connection: true,
        onboarding: 'facebook'
      });
    });

    it('omits optional fields and refuses non-https connect URLs', async () => {
      const { client, call } = setup(
        { body: { url: 'http://app.postproxy.dev/connect/abc' } },
        { body: { url: 'https://user:pw@app.postproxy.dev/connect' } },
        { body: { success: true } }
      );
      const input = { groupId: 'grp_1', platform: 'tiktok' as const, redirectUrl: 'https://api.postdee.test/r' };
      await expectApiError(client.initializeConnection(input), { kind: 'bad_response' });
      expect(call().body).toEqual({ platform: 'tiktok', redirect_url: 'https://api.postdee.test/r' });
      expect(call().headers['Idempotency-Key']).toBeUndefined();
      await expectApiError(client.initializeConnection(input), { kind: 'bad_response' });
      await expectApiError(client.initializeConnection(input), { kind: 'bad_response' });
    });

    it('refuses platforms outside the four PostDee targets', async () => {
      const { client, fetchImpl } = setup();
      await expect(client.initializeConnection({
        groupId: 'grp_1', platform: 'linkedin' as never, redirectUrl: 'https://api.postdee.test/r'
      })).rejects.toThrow(TypeError);
      expect(fetchImpl).not.toHaveBeenCalled();
    });
  });

  describe('profiles', () => {
    it('lists a group profiles from a data envelope', async () => {
      const { client, call } = setup({ body: { data: [profilePayload] } });

      await expect(client.listProfiles({ groupId: 'grp 1' })).resolves.toEqual([{
        id: 'prof_1',
        name: 'Seller Shop',
        username: 'seller',
        platformId: '12345',
        status: 'active',
        inactiveReason: null,
        platform: 'tiktok',
        profileGroupId: 'grp_1',
        expiresAt: null,
        avatarUrl: 'https://cdn.postproxy.test/a.png',
        platformUrl: 'https://www.tiktok.com/@seller',
        placementsSyncStatus: null
      }]);
      expect(call().path).toBe('/api/profiles');
      expect(call().query).toEqual({ profile_group_id: 'grp 1' });
    });

    it('accepts a bare array and follows reported pages', async () => {
      const { client, call } = setup(
        { body: { total: 2, page: 1, per_page: 1, data: [profilePayload] } },
        { body: { total: 2, page: 2, per_page: 1, data: [{ ...profilePayload, id: 'prof_2', platform: 'youtube' }] } },
        { body: [profilePayload] }
      );
      const paged = await client.listProfiles({ groupId: 'grp_1' });
      expect(paged.map((profile) => profile.id)).toEqual(['prof_1', 'prof_2']);
      expect(call(1).query).toEqual({ profile_group_id: 'grp_1', page: '2' });
      await expect(client.listProfiles({ groupId: 'grp_1' })).resolves.toHaveLength(1);
    });

    it('fails closed on duplicate, empty-page or malformed lists', async () => {
      const { client } = setup(
        { body: { total: 3, data: [profilePayload, profilePayload] } },
        { body: { total: 2, data: [profilePayload] } },
        { body: { total: 2, data: [] } },
        { body: { profiles: [profilePayload] } },
        { body: { data: [{ ...profilePayload, id: undefined }] } }
      );
      await expectApiError(client.listProfiles({ groupId: 'grp_1' }), { kind: 'bad_response' });
      await expectApiError(client.listProfiles({ groupId: 'grp_1' }), { kind: 'bad_response' });
      await expectApiError(client.listProfiles({ groupId: 'grp_1' }), { kind: 'bad_response' });
      await expectApiError(client.listProfiles({ groupId: 'grp_1' }), { kind: 'bad_response' });
    });

    it('reads one profile and treats unknown statuses as inactive', async () => {
      const { client, call } = setup({ body: { ...profilePayload, status: 'suspended', latest_stats: [] } });
      await expect(client.getProfile('prof_1')).resolves.toMatchObject({ id: 'prof_1', status: 'inactive' });
      expect(call().path).toBe('/api/profiles/prof_1');
    });

    it('deletes a profile and reports not_found', async () => {
      const { client, call } = setup({ body: {} }, { status: 404, body: { error: 'Not found' } });
      await expect(client.deleteProfile('prof_1')).resolves.toBe('deleted');
      await expect(client.deleteProfile('prof_1')).resolves.toBe('not_found');
      expect(call().method).toBe('DELETE');
    });

    it('lists Facebook Page placements', async () => {
      const { client, call } = setup({ body: { data: [
        { id: 'page_1', name: 'Shop Page', avatar_url: 'https://cdn.postproxy.test/p.png', metadata: {} },
        { id: null, name: 'Personal', avatar_url: null }
      ] } }, { body: { data: [{ id: 5, name: 'x' }] } });
      await expect(client.listPlacements('prof_fb')).resolves.toEqual([
        { id: 'page_1', name: 'Shop Page', avatarUrl: 'https://cdn.postproxy.test/p.png' },
        { id: null, name: 'Personal', avatarUrl: null }
      ]);
      expect(call().path).toBe('/api/profiles/prof_fb/placements');
      await expectApiError(client.listPlacements('prof_fb'), { kind: 'bad_response' });
    });
  });

  describe('posts', () => {
    it('creates a post with the documented body shape and Idempotency-Key', async () => {
      const { client, call } = setup({ status: 201, body: postPayload });

      const post = await client.createPost({
        groupId: 'grp_1',
        body: 'Hello',
        scheduledAt: '2026-11-23T03:00:00.000Z',
        draft: false,
        profileIds: ['prof_1'],
        mediaUrls: ['https://media.postdee.test/v.mp4'],
        platforms: { tiktok: { privacy_status: 'SELF_ONLY' } },
        idempotencyKey: 'post-1:TIKTOK'
      });

      expect(call().method).toBe('POST');
      expect(call().path).toBe('/api/posts');
      expect(call().headers['Idempotency-Key']).toBe('post-1:TIKTOK');
      expect(call().body).toEqual({
        post: { body: 'Hello', scheduled_at: '2026-11-23T03:00:00.000Z', draft: false },
        profiles: ['prof_1'],
        media: ['https://media.postdee.test/v.mp4'],
        platforms: { tiktok: { privacy_status: 'SELF_ONLY' } },
        profile_group_id: 'grp_1'
      });
      expect(post).toEqual({
        id: 'post_1',
        status: 'scheduled',
        draft: false,
        scheduledAt: '2026-11-23T03:00:00.000Z',
        createdAt: '2026-11-22T03:00:00.000Z',
        media: [{ id: 'med_1', status: 'processed', errorMessage: null, url: 'https://cdn.postproxy.test/v.mp4' }],
        platforms: [{
          platform: 'tiktok',
          profileId: 'prof_1',
          status: 'failed',
          error: 'Video too short',
          errorDetails: {
            platformErrorCode: '4001',
            platformErrorSubcode: null,
            platformErrorMessage: 'duration',
            postproxyNote: 'Use 3 s or longer'
          },
          attemptedAt: '2026-11-23T03:00:05.000Z',
          permalink: null
        }]
      });
    });

    it('requires an idempotency key and at least one profile', async () => {
      const { client, fetchImpl } = setup();
      const base = { groupId: 'grp_1', body: 'x', profileIds: ['prof_1'], mediaUrls: [] };
      await expect(client.createPost({ ...base, idempotencyKey: undefined as never })).rejects.toThrow(TypeError);
      await expect(client.createPost({ ...base, profileIds: [], idempotencyKey: 'k' })).rejects.toThrow(TypeError);
      expect(fetchImpl).not.toHaveBeenCalled();
    });

    it('reads a post with the group scope', async () => {
      const { client, call } = setup({ body: { id: 'post_1' } });
      await expect(client.getPost('post_1', { groupId: 'grp_1' })).resolves.toEqual({
        id: 'post_1', draft: false, scheduledAt: null, media: [], platforms: []
      });
      expect(call().path).toBe('/api/posts/post_1');
      expect(call().query).toEqual({ profile_group_id: 'grp_1' });
    });

    it('patches only the changed fields', async () => {
      const { client, call } = setup({ body: postPayload }, { body: postPayload });
      await client.updatePost('post_1', { scheduledAt: '2026-11-24T03:00:00.000Z' }, { idempotencyKey: 'edit-1', groupId: 'grp_1' });
      expect(call().method).toBe('PATCH');
      expect(call().query).toEqual({ profile_group_id: 'grp_1' });
      expect(call().headers['Idempotency-Key']).toBe('edit-1');
      expect(call().body).toEqual({ post: { scheduled_at: '2026-11-24T03:00:00.000Z' } });

      await client.updatePost('post_1', { body: 'New', draft: true, profileIds: ['prof_2'], mediaUrls: [], platforms: { youtube: { title: 'T' } } });
      expect(call(1).query).toEqual({});
      expect(call(1).headers['Idempotency-Key']).toBeUndefined();
      expect(call(1).body).toEqual({
        post: { body: 'New', draft: true },
        profiles: ['prof_2'],
        media: [],
        platforms: { youtube: { title: 'T' } }
      });
    });

    it('deletes a post without deleting it on the platform', async () => {
      const { client, call } = setup({ body: { deleted: true } }, { status: 404, body: { error: 'Not found' } });
      await expect(client.deletePost('post_1', { groupId: 'grp_1' })).resolves.toBe('deleted');
      await expect(client.deletePost('post_1')).resolves.toBe('not_found');
      expect(call().url).not.toContain('delete_on_platform');
      expect(call().query).toEqual({ profile_group_id: 'grp_1' });
      expect(call().body).toBeUndefined();
    });

    it('rejects malformed post shapes', async () => {
      const { client } = setup(
        { body: { id: 'post_1', platforms: {} } },
        { body: { id: 'post_1', draft: 'no' } },
        { body: { id: 'post_1', platforms: [{ status: 'published' }] } },
        { body: { id: 'post_1', media: [{ url: 'x' }] } }
      );
      for (let index = 0; index < 4; index += 1) {
        await expectApiError(client.getPost('post_1'), { kind: 'bad_response' });
      }
    });
  });

  describe('errors', () => {
    it.each([
      [401, 'unauthorized', false],
      [403, 'unauthorized', false],
      [404, 'not_found', false],
      [409, 'conflict', true],
      [400, 'validation', false],
      [422, 'validation', false],
      [405, 'validation', false],
      [500, 'unavailable', true],
      [502, 'unavailable', true],
      [503, 'unavailable', true]
    ] as const)('maps status %i to %s', async (status, kind, retryable) => {
      const { client } = setup({ status, body: { error: 'Something' } });
      await expectApiError(client.getPost('post_1'), { status, kind, retryable });
    });

    it('keeps sanitized validation messages without the API key', async () => {
      const { client } = setup(
        { status: 422, body: { errors: [`Bad key ${apiKey}`, 'Line\nbreak\u0007', 'x'.repeat(400), 42] } },
        { status: 400, body: { status: 400, error: 'Missing profiles', message: 'profiles is required' } },
        { status: 422, body: 'not json' }
      );
      const first = await expectApiError(client.createProfileGroup({ name: 'g', idempotencyKey: 'k' }), { kind: 'validation' });
      expect(first.messages).toEqual(['Bad key [redacted]', 'Line break', 'x'.repeat(300)]);
      const second = await expectApiError(client.createProfileGroup({ name: 'g', idempotencyKey: 'k' }), { kind: 'validation' });
      expect(second.messages).toEqual(['Missing profiles', 'profiles is required']);
      const third = await expectApiError(client.createProfileGroup({ name: 'g', idempotencyKey: 'k' }), { kind: 'validation' });
      expect(third.messages).toEqual([]);
    });

    it('keeps why a conflict was refused, without the API key', async () => {
      const { client } = setup({ status: 409, body: { error: `Group is still in use ${apiKey}` } });
      const conflict = await expectApiError(client.deleteProfileGroup('grp_1'), { status: 409, kind: 'conflict' });
      expect(conflict.messages).toEqual(['Group is still in use [redacted]']);
    });

    // Staging 2026-11-28: every connect got a 403 because the Free plan's two
    // profile groups were used up, and the logs could not say so.
    it('names the operation and flags a plan limit without keeping the refusal text', async () => {
      const { client } = setup(
        { status: 403, body: { error: 'Profile group limit reached. Upgrade your plan.' } },
        { status: 403, body: { error: 'Invalid API key' } },
        { status: 422, body: { errors: ['Plan limit reached'] } },
        { status: 402, body: { message: 'Upgrade required' } },
        { status: 429, body: { error: 'Rate limit exceeded' } },
        { status: 403, body: 'not json' }
      );
      const limit = await expectApiError(
        client.createProfileGroup({ name: 'g', idempotencyKey: 'k' }), { status: 403, kind: 'unauthorized' });
      expect(limit.operation).toBe('createProfileGroup');
      expect(limit.limitReached).toBe(true);
      // A refusal's text is never kept, only that it named a limit.
      expect(limit.messages).toEqual([]);

      const key = await expectApiError(
        client.initializeConnection({ groupId: 'grp_1', platform: 'tiktok', redirectUrl: 'https://postdee.test/r' }),
        { status: 403, kind: 'unauthorized' });
      expect(key.operation).toBe('initializeConnection');
      expect(key.limitReached).toBe(false);

      const validation = await expectApiError(
        client.createProfileGroup({ name: 'g', idempotencyKey: 'k' }), { status: 422, kind: 'validation' });
      expect(validation.limitReached).toBe(true);
      expect(validation.messages).toEqual(['Plan limit reached']);

      const payment = await expectApiError(client.listProfiles({ groupId: 'grp_1' }), { status: 402 });
      expect(payment.operation).toBe('listProfiles');
      expect(payment.limitReached).toBe(true);

      const rate = await expectApiError(client.listProfiles({ groupId: 'grp_1' }), { kind: 'rate_limited' });
      expect(rate.limitReached).toBe(false);

      const unparsed = await expectApiError(
        client.createProfileGroup({ name: 'g', idempotencyKey: 'k' }), { status: 403, kind: 'unauthorized' });
      expect(unparsed.limitReached).toBe(false);
    });

    // Publishing pauses every member only for a refused key (401); a 403
    // keeps the same kind for other callers but is told apart.
    it('tells a refused key (401) apart from a 403', async () => {
      const { client } = setup({ status: 401, body: { error: 'Invalid API key' } }, { status: 403, body: { error: 'Forbidden' } });
      const key = await expectApiError(client.createPost({
        groupId: 'grp_1', body: 'x', profileIds: ['prof_1'], mediaUrls: ['https://r2.test/v.mp4'], idempotencyKey: 'k'
      }), { status: 401, kind: 'unauthorized' });
      const refused = await expectApiError(client.getPost('post_1'), { status: 403, kind: 'unauthorized' });
      expect([isPostProxyKeyRefused(key), isPostProxyForbidden(key)]).toEqual([true, false]);
      expect([isPostProxyKeyRefused(refused), isPostProxyForbidden(refused)]).toEqual([false, true]);
      // Without a status (built in code), still read as a refused key.
      const bare = new PostProxyApiError({ operation: 'createPost', kind: 'unauthorized' });
      expect([isPostProxyKeyRefused(bare), isPostProxyForbidden(bare)]).toEqual([true, false]);
      for (const other of [
        new PostProxyApiError({ operation: 'getPost', status: 404, kind: 'not_found' }),
        new PostProxyRequestError({ operation: 'getPost', kind: 'network' }),
        new Error('403')
      ]) {
        expect([isPostProxyKeyRefused(other), isPostProxyForbidden(other)]).toEqual([false, false]);
      }
    });

    it('keeps the operation on a request that never got an answer', async () => {
      const fetchImpl = vi.fn<PostProxyFetch>().mockRejectedValueOnce(new Error('socket hang up'));
      const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl });
      const error = await client.createProfileGroup({ name: 'g', idempotencyKey: 'k' }).catch((caught: unknown) => caught);
      expect(error).toBeInstanceOf(PostProxyRequestError);
      expect((error as PostProxyRequestError).operation).toBe('createProfileGroup');
      expect((error as PostProxyRequestError).kind).toBe('network');
    });

    it('parses Retry-After seconds and dates and clamps them', async () => {
      const { client } = setup(
        { status: 429, body: { error: 'Slow down' }, headers: { 'retry-after': '30' } },
        { status: 429, body: { error: 'Slow down' } }
      );
      await expectApiError(client.getPost('post_1'), { kind: 'rate_limited', retryable: true, retryAfterMs: 30_000 });
      await expectApiError(client.getPost('post_1'), { kind: 'rate_limited', retryAfterMs: undefined });

      const nowMs = Date.parse('2026-11-22T00:00:00.000Z');
      expect(parseRetryAfterMs('Sun, 22 Nov 2026 00:02:00 GMT', nowMs)).toBe(120_000);
      expect(parseRetryAfterMs('0', nowMs)).toBe(1_000);
      expect(parseRetryAfterMs('Sat, 21 Nov 2026 00:00:00 GMT', nowMs)).toBe(1_000);
      expect(parseRetryAfterMs('86400', nowMs)).toBe(600_000);
      expect(parseRetryAfterMs('soon', nowMs)).toBeUndefined();
      expect(parseRetryAfterMs(null, nowMs)).toBeUndefined();
    });

    it('rejects malformed JSON on success', async () => {
      const { client } = setup({ body: '{"id":' }, { body: '' }, { body: [] });
      await expectApiError(client.getProfile('prof_1'), { kind: 'bad_response', retryable: false });
      await expectApiError(client.getProfile('prof_1'), { kind: 'bad_response' });
      await expectApiError(client.getProfile('prof_1'), { kind: 'bad_response' });
    });

    it('reports network failures as an unknown outcome', async () => {
      const fetchImpl = vi.fn<PostProxyFetch>().mockRejectedValue(new Error('socket hang up'));
      const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl });
      const error = await client.deletePost('post_1').catch((caught: unknown) => caught);
      expect(error).toBeInstanceOf(PostProxyRequestError);
      expect(error).toMatchObject({ kind: 'network', retryable: true });
    });

    it('aborts a request after the timeout', async () => {
      const fetchImpl = vi.fn<PostProxyFetch>((_url, init) => new Promise((_resolve, reject) => {
        init.signal?.addEventListener('abort', () => reject(new Error('aborted')));
      }));
      const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl, timeoutMs: 20 });
      const error = await client.createPost({
        groupId: 'grp_1', body: 'x', profileIds: ['prof_1'], mediaUrls: [], idempotencyKey: 'k'
      }).catch((caught: unknown) => caught);
      expect(error).toBeInstanceOf(PostProxyRequestError);
      expect(error).toMatchObject({ kind: 'timeout', retryable: true });
    });

    it('never exposes the API key, request body, or response body in errors', async () => {
      const secretBody = 'customer caption text';
      const responseSecret = 'response-only-detail';
      const errors: unknown[] = [];
      const statuses = [401, 404, 409, 422, 429, 500];
      for (const status of statuses) {
        const { client } = setup({ status, body: { error: `${responseSecret} ${apiKey}`, errors: [`${apiKey}`] } });
        errors.push(await client.createPost({
          groupId: 'grp_1', body: secretBody, profileIds: ['prof_1'], mediaUrls: [], idempotencyKey: 'k'
        }).catch((caught: unknown) => caught));
      }
      const malformed = setup({ body: `{"leak":"${apiKey}"` });
      errors.push(await malformed.client.getPost('post_1').catch((caught: unknown) => caught));
      const throwing = createPostProxyClient({
        apiKey,
        baseUrl,
        fetchImpl: vi.fn<PostProxyFetch>().mockRejectedValue(new Error(`failed with ${apiKey} ${secretBody}`))
      });
      errors.push(await throwing.createPost({
        groupId: 'grp_1', body: secretBody, profileIds: ['prof_1'], mediaUrls: [], idempotencyKey: 'k'
      }).catch((caught: unknown) => caught));

      expect(errors).toHaveLength(statuses.length + 2);
      for (const error of errors) {
        expect(error).toBeInstanceOf(Error);
        const visible = [
          (error as Error).message,
          (error as Error).stack ?? '',
          String(error),
          JSON.stringify(error),
          JSON.stringify((error as { cause?: unknown }).cause ?? null)
        ].join('\n');
        expect(visible).not.toContain(apiKey);
        expect(visible).not.toContain(secretBody);
        expect((error as Error).message).not.toContain(responseSecret);
      }
    });
  });
});
