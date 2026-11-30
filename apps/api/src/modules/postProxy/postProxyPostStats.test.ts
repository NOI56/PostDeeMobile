import { describe, expect, it, vi } from 'vitest';

import { PostProxyApiError, createPostProxyClient, type PostProxyFetch } from './postProxyClient.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { parsePostProxyPostStats } from './postProxyPostStats.js';

const apiKey = 'pp_live_SECRET_KEY_123';
const baseUrl = 'https://api.postproxy.test';

const reply = (status: number, body: unknown) => ({
  ok: status >= 200 && status < 300,
  status,
  headers: { get: () => null },
  text: async () => (typeof body === 'string' ? body : JSON.stringify(body))
});

// The documented example answer (https://postproxy.dev/reference/posts/, stats).
const documentedAnswer = {
  data: {
    abc123: {
      platforms: [{
        profile_id: 'prof_abc',
        platform: 'instagram',
        records: [
          {
            stats: { impressions: 1200, likes: 85, comments: 12, saved: 8 },
            raw_stats: { views: 1200, likes: 85, comments: 12, saved: 8 },
            recorded_at: '2026-02-20T12:00:00Z'
          },
          {
            stats: { impressions: 1523, likes: 102, comments: 15, saved: 12 },
            raw_stats: { views: 1523, likes: 102, comments: 15, saved: 12 },
            recorded_at: '2026-02-21T04:00:00Z'
          }
        ]
      }]
    },
    def456: {
      platforms: [{
        profile_id: 'prof_def',
        platform: 'twitter',
        records: [{
          stats: { impressions: 430, likes: 22, retweets: 5 },
          raw_stats: { impression_count: 430, like_count: 22, retweet_count: 5 },
          recorded_at: '2026-02-20T12:00:00Z'
        }]
      }]
    }
  }
};

describe('PostProxy post stats', () => {
  it('reads GET /api/posts/stats with a comma list of up to 50 post ids', async () => {
    const fetchImpl = vi.fn<PostProxyFetch>().mockResolvedValue(reply(200, documentedAnswer));
    const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl });

    const stats = await client.getPostStats({ postIds: ['abc123', ' def456 ', 'abc123'] });

    const [url, init] = fetchImpl.mock.calls[0]!;
    const parsed = new URL(url);
    expect(init.method).toBe('GET');
    expect(parsed.pathname).toBe('/api/posts/stats');
    expect(parsed.searchParams.get('post_ids')).toBe('abc123,def456');
    expect((init.headers as Record<string, string>).Authorization).toBe(`Bearer ${apiKey}`);
    expect(stats).toEqual([
      {
        postId: 'abc123',
        platforms: [{
          platform: 'instagram', profileId: 'prof_abc',
          records: [
            {
              stats: { impressions: 1200, likes: 85, comments: 12, saved: 8 },
              rawStats: { views: 1200, likes: 85, comments: 12, saved: 8 },
              recordedAt: '2026-02-20T12:00:00.000Z'
            },
            {
              stats: { impressions: 1523, likes: 102, comments: 15, saved: 12 },
              rawStats: { views: 1523, likes: 102, comments: 15, saved: 12 },
              recordedAt: '2026-02-21T04:00:00.000Z'
            }
          ]
        }]
      },
      {
        postId: 'def456',
        platforms: [{
          platform: 'twitter', profileId: 'prof_def',
          records: [{
            stats: { impressions: 430, likes: 22, retweets: 5 },
            rawStats: { impression_count: 430, like_count: 22, retweet_count: 5 },
            recordedAt: '2026-02-20T12:00:00.000Z'
          }]
        }]
      }
    ]);
  });

  it('refuses an empty list, more than 50 ids and ids with commas before calling', async () => {
    const fetchImpl = vi.fn<PostProxyFetch>();
    const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl });
    await expect(client.getPostStats({ postIds: [] })).rejects.toThrow(TypeError);
    await expect(client.getPostStats({ postIds: Array.from({ length: 51 }, (_, i) => `p${i}`) })).rejects.toThrow(TypeError);
    await expect(client.getPostStats({ postIds: ['a,b'] })).rejects.toThrow(TypeError);
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it('rejects an answer without the data map as bad_response and classifies errors', async () => {
    const fetchImpl = vi.fn<PostProxyFetch>()
      .mockResolvedValueOnce(reply(200, { posts: [] }))
      .mockResolvedValueOnce(reply(429, { error: 'slow down' }))
      .mockResolvedValueOnce(reply(401, { error: 'bad key' }));
    const client = createPostProxyClient({ apiKey, baseUrl, fetchImpl });
    await expect(client.getPostStats({ postIds: ['a'] })).rejects.toMatchObject({ kind: 'bad_response', operation: 'getPostStats' });
    await expect(client.getPostStats({ postIds: ['a'] })).rejects.toMatchObject({ kind: 'rate_limited' });
    const error = await client.getPostStats({ postIds: ['a'] }).catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(PostProxyApiError);
    expect(error).toMatchObject({ kind: 'unauthorized' });
  });

  it('keeps whole non-negative counters only, skips malformed snapshots and sorts oldest first', () => {
    expect(parsePostProxyPostStats({
      data: {
        p1: {
          platforms: [{
            platform: 'youtube',
            records: [
              { stats: { impressions: 9, likes: 1 }, raw_stats: null, recorded_at: '2026-12-01T10:00:00Z' },
              { stats: { impressions: 5, likes: -1, rate: 0.5, label: 'x' }, recorded_at: '2026-12-01T08:00:00Z' },
              { stats: { impressions: 7 }, recorded_at: 'not a date' },
              { stats: 'nope', recorded_at: '2026-12-01T09:00:00Z' }
            ]
          }]
        },
        p2: {}
      }
    })).toEqual([
      {
        postId: 'p1',
        platforms: [{
          platform: 'youtube',
          records: [
            { stats: { impressions: 5 }, rawStats: null, recordedAt: '2026-12-01T08:00:00.000Z' },
            { stats: { impressions: 9, likes: 1 }, rawStats: null, recordedAt: '2026-12-01T10:00:00.000Z' }
          ]
        }]
      },
      { postId: 'p2', platforms: [] }
    ]);
    expect(parsePostProxyPostStats({ data: [] })).toBeUndefined();
    expect(parsePostProxyPostStats({ data: { p1: { platforms: {} } } })).toBeUndefined();
    expect(parsePostProxyPostStats({ data: { p1: { platforms: [{ records: [] }] } } })).toBeUndefined();
  });

  it('fake client answers the stats set for known ids only and records requests', async () => {
    const fake = createFakePostProxyClient();
    fake.setPostStats('post_9', [{ platform: 'tiktok', records: [
      { stats: { impressions: 3 }, rawStats: null, recordedAt: '2026-12-01T00:00:00.000Z' }
    ] }]);
    await expect(fake.getPostStats({ postIds: ['post_9', 'post_10'] })).resolves.toEqual([
      { postId: 'post_9', platforms: [{ platform: 'tiktok', records: [
        { stats: { impressions: 3 }, rawStats: null, recordedAt: '2026-12-01T00:00:00.000Z' }
      ] }] }
    ]);
    expect(fake.statsRequests).toEqual([['post_9', 'post_10']]);
    await expect(fake.getPostStats({ postIds: [] })).rejects.toThrow(TypeError);
  });
});
