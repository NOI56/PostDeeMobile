import { describe, expect, it, vi } from 'vitest';

import { PostProxyApiError, PostProxyRequestError, createPostProxyClient, type PostProxyFetch } from './postProxyClient.js';

// PostProxy's per-post comments list and pin (Comments API reference, read
// 2026-12-18), used by first comment checks.
const apiKey = 'pp_live_SECRET_KEY_123';
const baseUrl = 'https://api.postproxy.test';

type Reply = { status?: number; body?: unknown };

const setup = (...replies: Reply[]) => {
  const fetchImpl = vi.fn<PostProxyFetch>();
  for (const { status = 200, body } of replies) {
    fetchImpl.mockResolvedValueOnce({
      ok: status >= 200 && status < 300,
      status,
      headers: { get: () => null },
      text: async () => (body === undefined ? '' : typeof body === 'string' ? body : JSON.stringify(body))
    });
  }
  const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl });
  const call = (index = 0) => {
    const [url, init] = fetchImpl.mock.calls[index]!;
    const parsed = new URL(url);
    return { method: init.method, path: parsed.pathname, query: Object.fromEntries(parsed.searchParams.entries()), body: init.body };
  };
  return { client, fetchImpl, call };
};

const commentPage = {
  total: 42,
  page: 2,
  per_page: 50,
  data: [
    {
      id: 'abc123xyz', external_id: '17858893269123456', body: 'Great post!', status: 'synced',
      author_username: 'someuser', author_external_id: '12345', metadata: { follower_count: 482 },
      parent_external_id: null, like_count: 3, is_hidden: false, permalink: null, platform_data: { pinned: true },
      attachments: [], posted_at: '2026-03-25T10:00:00.000Z', created_at: '2026-03-25T10:01:00.000Z',
      replies: [{
        id: 'def456abc', body: 'Thanks!', status: 'published', author_username: 'author',
        parent_external_id: '17858893269123456', platform_data: null, replies: [{ id: 'nested' }]
      }]
    },
    {
      id: 'ghi789def', body: 'Link in bio', status: 'failed', platform_data: { pinned: false },
      error: 'Rejected', error_details: { platform_error_code: '1', postproxy_note: 'May have been delivered' }
    },
    { body: 'no id is skipped' },
    'not a comment',
    { id: 'empty', body: null }
  ]
};

describe('PostProxy comments', () => {
  it('lists one page of a post\'s comments for one profile with only the fields checks use', async () => {
    const { client, call } = setup({ body: commentPage });

    const page = await client.listPostComments({
      postId: 'post/1', profileId: 'prof_1', page: 2, perPage: 50, from: '2026-12-18T09:50:00Z'
    });

    expect(call()).toEqual({
      method: 'GET', path: '/api/posts/post%2F1/comments', body: undefined,
      query: { profile_id: 'prof_1', page: '2', per_page: '50', from: '2026-12-18T09:50:00.000Z' }
    });
    expect(page).toEqual({
      total: 42, page: 2, perPage: 50,
      comments: [
        {
          id: 'abc123xyz', body: 'Great post!', status: 'synced', pinned: true, providerNote: false,
          replies: [{ id: 'def456abc', body: 'Thanks!', status: 'published', providerNote: false, replies: [] }]
        },
        { id: 'ghi789def', body: 'Link in bio', status: 'failed', pinned: false, providerNote: true, replies: [] },
        { id: 'empty', body: null, providerNote: false, replies: [] }
      ]
    });
    // Authors and the note's text are never read into the result.
    expect(JSON.stringify(page)).not.toMatch(/someuser|author|May have been delivered|follower/);
  });

  it('accepts a bare list and leaves out paging it was not given', async () => {
    const { client, call } = setup({ body: [{ id: 'c1', body: 'Hi', status: 'published' }] });
    await expect(client.listPostComments({ postId: 'post_1', profileId: 'prof_1' })).resolves.toEqual({
      comments: [{ id: 'c1', body: 'Hi', status: 'published', providerNote: false, replies: [] }]
    });
    expect(call().query).toEqual({ profile_id: 'prof_1' });
  });

  it.each([
    [405, 'validation'], [404, 'not_found'], [422, 'validation'], [429, 'rate_limited'], [503, 'unavailable']
  ] as const)('rejects a %i answer as %s', async (status, kind) => {
    const { client } = setup({ status, body: { error: 'Unsupported method for tiktok' } });
    await expect(client.listPostComments({ postId: 'post_1', profileId: 'prof_1' }))
      .rejects.toMatchObject({ name: 'PostProxyApiError', status, kind });
  });

  it('rejects an answer without a list as a bad response, and a dropped request as a request error', async () => {
    const bad = setup({ body: { data: 'nope' } });
    await expect(bad.client.listPostComments({ postId: 'post_1', profileId: 'prof_1' }))
      .rejects.toMatchObject({ kind: 'bad_response' });
    const fetchImpl = vi.fn<PostProxyFetch>().mockRejectedValue(new Error('socket hang up'));
    const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl });
    await expect(client.listPostComments({ postId: 'post_1', profileId: 'prof_1' }))
      .rejects.toBeInstanceOf(PostProxyRequestError);
  });

  it('refuses a request it cannot build before calling PostProxy', async () => {
    const { client, fetchImpl } = setup();
    await expect(client.listPostComments({ postId: 'post_1', profileId: ' ' })).rejects.toBeInstanceOf(TypeError);
    await expect(client.listPostComments({ postId: 'post_1', profileId: 'prof_1', page: 0 })).rejects.toBeInstanceOf(TypeError);
    await expect(client.listPostComments({ postId: 'post_1', profileId: 'prof_1', from: 'later' })).rejects.toBeInstanceOf(TypeError);
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it('asks for a pin and reads whether PostProxy accepted it', async () => {
    const { client, call } = setup({ body: { accepted: true } }, { body: '' }, { body: { accepted: false } });

    await expect(client.pinComment({ postId: 'post_1', commentId: 'cmt 1', profileId: 'prof_1' }))
      .resolves.toEqual({ accepted: true });
    expect(call()).toEqual({
      method: 'POST', path: '/api/posts/post_1/comments/cmt%201/pin', query: { profile_id: 'prof_1' }, body: undefined
    });
    await expect(client.pinComment({ postId: 'post_1', commentId: 'c', profileId: 'prof_1' })).resolves.toEqual({ accepted: true });
    await expect(client.pinComment({ postId: 'post_1', commentId: 'c', profileId: 'prof_1' })).resolves.toEqual({ accepted: false });
  });

  it('rejects a refused pin with its status', async () => {
    const { client } = setup({ status: 405, body: { error: 'Unsupported method for instagram' } });
    const error = await client.pinComment({ postId: 'post_1', commentId: 'c', profileId: 'prof_1' }).catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(PostProxyApiError);
    expect(error).toMatchObject({ status: 405, kind: 'validation' });
    expect(String(error)).not.toContain(apiKey);
  });
});
