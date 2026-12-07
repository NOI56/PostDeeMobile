import { describe, expect, it, vi } from 'vitest';

import {
  PostPeerPublishOutcomeUnknownError,
  createPostPeerPublisher,
  postPeerFirstBackgroundCheckDelayMs
} from './postPeerPublisher.js';
import {
  PlatformPublishRejectionError,
  PublishOutcomeUnknownError,
  PublishResultPendingError,
  readPublicPublishFailureMessage
} from './publishWorker.js';

// B3 (launch audit 2026-12-08): a PostPeer post still processing when the
// publish call stops waiting is not a failure. Its PostPeer id is saved
// before the wait, and a wait that runs out leaves it to the background
// result check (inProcessPublishResults.ts).

const accepted = { ok: true, status: 202, json: async () => ({ success: true, status: 'publishing', postId: 'pp-1' }) };
const stillPublishing = {
  ok: true, status: 200,
  json: async () => ({ success: true, post: { postId: 'pp-1', status: 'publishing', platforms: [{ platform: 'tiktok', status: 'publishing' }] } })
};
const publishedTikTok = {
  ok: true, status: 200,
  json: async () => ({
    success: true,
    post: {
      postId: 'pp-1', status: 'published',
      platforms: [{ platform: 'tiktok', status: 'published', platformPostId: '7300000000000000001',
        platformPostUrl: 'https://www.tiktok.com/@seller/video/7300000000000000001' }]
    }
  })
};
const failedTikTok = (error: string) => ({
  ok: true, status: 200,
  json: async () => ({ success: true, post: { postId: 'pp-1', status: 'failed', platforms: [{ platform: 'tiktok', status: 'failed', error }] } })
});

describe('PostPeer publishes still processing when the wait ends', () => {
  it('saves the PostPeer post id before the first status check', async () => {
    const events: string[] = [];
    const onProviderAccepted = vi.fn(async ({ providerPostId }: { providerPostId: string }) => {
      events.push(`saved ${providerPostId}`);
      return true;
    });
    const publisher = createPostPeerPublisher({
      apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', accountIds: { TIKTOK: 'tt' },
      pollIntervalMs: 0, maxPollAttempts: 2,
      fetchImpl: async (url, init) => {
        events.push(`${init.method} ${url.replace('https://api.postpeer.test', '')}`);
        return url.endsWith('/v1/posts') ? accepted : stillPublishing;
      }
    });

    await publisher.publish({ userId: 'seller', postId: 'post-1', platform: 'TIKTOK', onProviderAccepted })
      .catch(() => undefined);

    expect(events).toEqual(['POST /v1/posts', 'saved pp-1', 'GET /v1/posts/pp-1', 'GET /v1/posts/pp-1']);
  });

  it('ends a wait that runs out as still processing, never as a failure, once the id is saved', async () => {
    const publisher = createPostPeerPublisher({
      apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', accountIds: { TIKTOK: 'tt' },
      pollIntervalMs: 0, maxPollAttempts: 3,
      fetchImpl: async (url) => (url.endsWith('/v1/posts') ? accepted : stillPublishing)
    });

    const error = await publisher.publish({
      userId: 'seller', postId: 'post-1', platform: 'TIKTOK', onProviderAccepted: async () => true
    }).catch((caught: unknown) => caught);

    expect(error).toBeInstanceOf(PublishResultPendingError);
    expect(error).not.toBeInstanceOf(PublishOutcomeUnknownError);
    expect((error as PublishResultPendingError).providerPostId).toBe('pp-1');
  });

  it.each([
    ['could not be saved', async () => false],
    ['failed to save', async () => { throw new Error('database unavailable'); }]
  ])('keeps the unknown outcome when the id %s', async (_case, onProviderAccepted) => {
    const publisher = createPostPeerPublisher({
      apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', accountIds: { TIKTOK: 'tt' },
      pollIntervalMs: 0, maxPollAttempts: 2,
      fetchImpl: async (url) => (url.endsWith('/v1/posts') ? accepted : stillPublishing)
    });

    await expect(publisher.publish({ userId: 'seller', postId: 'post-1', platform: 'TIKTOK', onProviderAccepted }))
      .rejects.toBeInstanceOf(PostPeerPublishOutcomeUnknownError);
  });

  it('caps the saved wait by the clock and schedules the first background check a minute after it', async () => {
    let clock = Date.parse('2026-12-08T03:00:00.000Z');
    const gets = vi.fn();
    const onProviderAccepted = vi.fn(async () => true);
    const publisher = createPostPeerPublisher({
      apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', accountIds: { TIKTOK: 'tt' },
      pollIntervalMs: 2_000, maxPollAttempts: 60, maxPollDurationMs: 10_000,
      now: () => new Date(clock).toISOString(),
      sleep: async (ms) => { clock += ms; },
      fetchImpl: async (url) => {
        if (url.endsWith('/v1/posts')) return accepted;
        gets();
        return stillPublishing;
      }
    });

    await expect(publisher.publish({ userId: 'seller', postId: 'post-1', platform: 'TIKTOK', onProviderAccepted }))
      .rejects.toBeInstanceOf(PublishResultPendingError);

    expect(gets.mock.calls.length).toBeLessThanOrEqual(5);
    expect(onProviderAccepted).toHaveBeenCalledWith({
      providerPostId: 'pp-1',
      nextCheckAt: new Date(Date.parse('2026-12-08T03:00:00.000Z') + 10_000 + postPeerFirstBackgroundCheckDelayMs).toISOString()
    });
  });

  it('still returns a final result found during the wait', async () => {
    const publisher = createPostPeerPublisher({
      apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', accountIds: { TIKTOK: 'tt' },
      pollIntervalMs: 0, maxPollAttempts: 3, now: () => '2026-12-08T03:00:00.000Z',
      fetchImpl: async (url) => (url.endsWith('/v1/posts') ? accepted : publishedTikTok)
    });

    const result = await publisher.publish({
      userId: 'seller', postId: 'post-1', platform: 'TIKTOK', onProviderAccepted: async () => true
    });

    expect(result).toEqual({
      platform: 'TIKTOK', status: 'PUBLISHED',
      externalPostId: 'https://www.tiktok.com/@seller/video/7300000000000000001',
      providerPostId: 'pp-1', deliveryOutcome: 'PRIVATE', publishedAt: '2026-12-08T03:00:00.000Z'
    });
  });
});

describe('PostPeer background result check', () => {
  const createChecker = (response: unknown, now = '2026-12-08T04:00:00.000Z') => {
    const calls: Array<{ url: string; method?: string }> = [];
    const publisher = createPostPeerPublisher({
      apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', accountIds: { TIKTOK: 'tt' }, now: () => now,
      fetchImpl: async (url, init) => {
        calls.push({ url, method: init.method });
        if (response instanceof Error) throw response;
        return response as typeof stillPublishing;
      }
    });
    return { checkResult: publisher.checkResult!, calls };
  };
  const input = { userId: 'seller', postId: 'post-1', platform: 'TIKTOK' as const, providerPostId: 'pp-1' };

  it('reads only PostPeer\'s status (GET, never a new post)', async () => {
    const { checkResult, calls } = createChecker(stillPublishing);
    await expect(checkResult(input)).resolves.toEqual({ status: 'PUBLISHING' });
    expect(calls).toEqual([{ url: 'https://api.postpeer.test/v1/posts/pp-1', method: 'GET' }]);
  });

  it('returns the same receipt as a publish call once published', async () => {
    const { checkResult } = createChecker(publishedTikTok);
    await expect(checkResult(input)).resolves.toEqual({
      platform: 'TIKTOK', status: 'PUBLISHED',
      externalPostId: 'https://www.tiktok.com/@seller/video/7300000000000000001',
      providerPostId: 'pp-1', deliveryOutcome: 'PRIVATE', publishedAt: '2026-12-08T04:00:00.000Z'
    });
  });

  it('reports a failure PostPeer reported for sure, mapped to the public messages', async () => {
    const generic = await createChecker(failedTikTok('quota')).checkResult(input);
    expect(generic.status).toBe('FAILED');
    expect(readPublicPublishFailureMessage((generic as { error: unknown }).error, 'TIKTOK'))
      .toBe('Publishing to this platform failed. Please try again later.');
    const frameRate = await createChecker(failedTikTok('frame_rate_check_failed')).checkResult(input);
    expect((frameRate as { error: unknown }).error).toBeInstanceOf(PlatformPublishRejectionError);
  });

  it.each([
    ['a non-OK answer', { ok: false, status: 500, json: async () => ({}) }],
    ['a network failure', new Error('connection reset')]
  ])('throws for %s, so the check tries again later', async (_case, response) => {
    await expect(createChecker(response).checkResult(input)).rejects.toThrow();
  });
});
