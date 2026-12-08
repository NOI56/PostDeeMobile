import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore, type Platform, type PostStore, type QueuedPost } from '../modules/posts/postStore.js';
import type { BullMqPublishJobData } from '../modules/queue/bullMqPublishQueue.js';
import { UploadSessionConflictError } from '../modules/uploads/uploadSessionStore.js';
import {
  createInProcessPublishResults,
  inProcessResultGiveUpMs,
  inProcessStalePublishMs
} from './inProcessPublishResults.js';
import { createPostPeerPublisher } from './postPeerPublisher.js';
import {
  PublishOutcomeUnknownError,
  PublishResultPendingError,
  processPublishJobForPost,
  type PlatformPublishInput,
  type PlatformPublishResultCheck
} from './publishWorker.js';

// B2 + B3 (launch audit 2026-12-08): free-plan posts on the in-process
// publisher (PostPeer) never end as "failed" while PostPeer may still
// publish them, and a restart never leaves a post PUBLISHING forever.

const unconfirmedMessage = 'Publishing result could not be confirmed. Check the platform before trying again.';
const genericFailure = 'Publishing to this platform failed. Please try again later.';
const start = Date.parse('2026-12-08T03:00:00.000Z');

const createClock = () => {
  let current = start;
  return {
    now: () => new Date(current).toISOString(),
    advance: (ms: number) => { current += ms; },
    at: (ms: number) => new Date(start + ms).toISOString()
  };
};

const createFreePost = async (postStore: PostStore, userId: string, platforms: Platform[]) =>
  postStore.create({ userId, caption: 'Clip', videoS3Key: `uploads/${userId}/clip.mp4`, platforms });

const jobFor = (post: QueuedPost, now: string): BullMqPublishJobData => ({
  userId: post.userId, postId: post.id, caption: post.caption, videoS3Key: post.videoS3Key,
  platforms: post.platforms, runAt: now, status: 'READY'
});

const published = ({ platform, postId }: Pick<PlatformPublishInput, 'platform' | 'postId'>, at: string) => ({
  platform, status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const,
  externalPostId: `${platform}-${postId}`, providerPostId: `pp-${platform}`, publishedAt: at
});

// A publisher whose TikTok post is accepted but still processing when the
// publish call stops waiting; other platforms publish at once.
const createPendingPublisher = (clock: ReturnType<typeof createClock>, pending: Platform[] = ['TIKTOK']) => {
  const results = new Map<Platform, PlatformPublishResultCheck | Error>();
  const publisher = {
    publish: vi.fn(async (input: PlatformPublishInput) => {
      if (!pending.includes(input.platform)) return published(input, clock.now());
      const saved = await input.onProviderAccepted?.({
        providerPostId: `pp-${input.platform}`, nextCheckAt: clock.at(3 * 60_000)
      });
      if (!saved) throw new PublishOutcomeUnknownError('not saved');
      throw new PublishResultPendingError(`pp-${input.platform}`);
    }),
    checkResult: vi.fn(async ({ platform }: { platform: Platform }): Promise<PlatformPublishResultCheck> => {
      const result = results.get(platform) ?? { status: 'PUBLISHING' as const };
      if (result instanceof Error) throw result;
      return result;
    })
  };
  return { publisher, results };
};

const createFixture = async (platforms: Platform[] = ['TIKTOK'], userId = 'free-member') => {
  const clock = createClock();
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const post = await createFreePost(postStore, userId, platforms);
  const notifyPublishResult = vi.fn(async () => undefined);
  const onPostSettled = vi.fn(async () => undefined);
  const { publisher, results } = createPendingPublisher(clock);
  const checker = createInProcessPublishResults({
    postStore, platformPublishStore, checkResult: publisher.checkResult,
    notifier: { notifyPublishResult }, onPostSettled, now: clock.now
  });
  const publishPost = () => processPublishJobForPost({
    jobData: jobFor(post, clock.now()), postStore, publisher, platformPublishStore,
    notifier: { notifyPublishResult }, now: clock.now, deferUnconfirmedResults: true
  });
  const recordFor = async (platform: Platform) =>
    (await platformPublishStore.listForPostIds([post.id])).find((record) => record.platform === platform);
  const units = () => postStore.countMonthlyPostUnits({ userId, now: clock.now() });
  return { clock, postStore, platformPublishStore, post, notifyPublishResult, onPostSettled, publisher, results,
    checker, publishPost, recordFor, units };
};

describe('in-process publishes PostPeer is still processing', () => {
  afterEach(() => { vi.restoreAllMocks(); });

  it('saves the PostPeer id before waiting, using the real PostPeer publisher', async () => {
    const clock = createClock();
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const post = await createFreePost(postStore, 'free-real', ['TIKTOK']);
    const seenDuringWait: unknown[] = [];
    const publisher = createPostPeerPublisher({
      apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', accountIds: { TIKTOK: 'tt' },
      pollIntervalMs: 0, maxPollAttempts: 2, now: clock.now,
      fetchImpl: async (url) => {
        if (url.endsWith('/v1/posts')) {
          return { ok: true, status: 202, json: async () => ({ success: true, status: 'publishing', postId: 'pp-real' }) };
        }
        seenDuringWait.push(await platformPublishStore.listForPostIds([post.id]));
        return { ok: true, status: 200, json: async () => ({ success: true, status: 'publishing', postId: 'pp-real' }) };
      }
    });
    const notifyPublishResult = vi.fn(async () => undefined);

    const result = await processPublishJobForPost({
      jobData: jobFor(post, clock.now()), postStore, publisher, platformPublishStore,
      notifier: { notifyPublishResult }, now: clock.now, deferUnconfirmedResults: true
    });

    expect(seenDuringWait[0]).toEqual([expect.objectContaining({
      platform: 'TIKTOK', status: 'PUBLISHING', providerPostId: 'pp-real'
    })]);
    expect(result).toMatchObject({ status: 'PUBLISHING', pendingPlatforms: ['TIKTOK'], platformResults: [] });
    expect(result.requiresReconciliation).toBeUndefined();
    expect(post.status).toBe('PUBLISHING');
    expect(notifyPublishResult).not.toHaveBeenCalled();
  });

  it('leaves the platform PUBLISHING with no FAILED result, no push and its unit spent', async () => {
    const fixture = await createFixture();

    const result = await fixture.publishPost();

    expect(result.status).toBe('PUBLISHING');
    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'PUBLISHING', providerPostId: 'pp-TIKTOK' });
    expect(fixture.post.status).toBe('PUBLISHING');
    expect(fixture.notifyPublishResult).not.toHaveBeenCalled();
    expect(fixture.post.refundedPlatforms).toBeUndefined();
    expect(await fixture.units()).toBe(1);
  });

  it('saves the other platform\'s final result at once and keeps the post PUBLISHING', async () => {
    const fixture = await createFixture(['TIKTOK', 'YOUTUBE_SHORTS']);

    await fixture.publishPost();

    expect(await fixture.recordFor('YOUTUBE_SHORTS')).toMatchObject({ status: 'PUBLISHED', externalPostId: `YOUTUBE_SHORTS-${fixture.post.id}` });
    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'PUBLISHING' });
    expect(fixture.post.status).toBe('PUBLISHING');
    expect(fixture.notifyPublishResult).not.toHaveBeenCalled();
  });

  it('keeps the earlier unknown outcome when the wait is not deferred (BullMQ worker)', async () => {
    const fixture = await createFixture();
    vi.spyOn(console, 'error').mockImplementation(() => undefined);

    const result = await processPublishJobForPost({
      jobData: jobFor(fixture.post, fixture.clock.now()), postStore: fixture.postStore, publisher: fixture.publisher,
      platformPublishStore: fixture.platformPublishStore, notifier: { notifyPublishResult: fixture.notifyPublishResult },
      now: fixture.clock.now
    });

    expect(result).toMatchObject({ status: 'FAILED', requiresReconciliation: true, unconfirmedPlatforms: ['TIKTOK'] });
    expect(fixture.post.status).toBe('FAILED');
    // The push never says "failed" for an unknown outcome.
    expect(fixture.notifyPublishResult).toHaveBeenCalledWith({
      userId: 'free-member', postId: fixture.post.id, outcome: 'FAILED',
      failedPlatforms: ['TIKTOK'], unconfirmedPlatforms: ['TIKTOK']
    });
  });
});

describe('background result check', () => {
  afterEach(() => { vi.restoreAllMocks(); });

  it('does not read a platform before its first check time', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();

    fixture.clock.advance(2 * 60_000);
    await fixture.checker.checkDueResultsOnce();

    expect(fixture.publisher.checkResult).not.toHaveBeenCalled();
  });

  it('records a published result with its receipt, finishes the post and pushes once', async () => {
    const fixture = await createFixture(['TIKTOK', 'YOUTUBE_SHORTS']);
    await fixture.publishPost();
    fixture.clock.advance(4 * 60_000);
    fixture.results.set('TIKTOK', published({ platform: 'TIKTOK', postId: fixture.post.id }, fixture.clock.now()));

    await fixture.checker.checkDueResultsOnce();
    await fixture.checker.checkDueResultsOnce();
    await fixture.checker.recoverInterruptedOnce();

    expect(await fixture.recordFor('TIKTOK')).toEqual(expect.objectContaining({
      status: 'PUBLISHED', externalPostId: `TIKTOK-${fixture.post.id}`, providerPostId: 'pp-TIKTOK',
      deliveryOutcome: 'LIVE', publishedAt: fixture.clock.now()
    }));
    expect(fixture.post.status).toBe('PUBLISHED');
    expect(fixture.post.publishedAt).toBe(fixture.clock.now());
    expect(fixture.notifyPublishResult.mock.calls).toEqual([[{
      userId: 'free-member', postId: fixture.post.id, outcome: 'PUBLISHED'
    }]]);
    expect(fixture.onPostSettled).toHaveBeenCalledOnce();
    expect(fixture.publisher.checkResult).toHaveBeenCalledOnce();
  });

  it('tells the push that TikTok got a draft the member must post in TikTok', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();
    fixture.clock.advance(4 * 60_000);
    fixture.results.set('TIKTOK', {
      ...published({ platform: 'TIKTOK', postId: fixture.post.id }, fixture.clock.now()), deliveryOutcome: 'DRAFT'
    });

    await fixture.checker.checkDueResultsOnce();

    expect(fixture.post.status).toBe('PUBLISHED');
    expect(fixture.notifyPublishResult.mock.calls).toEqual([[{
      userId: 'free-member', postId: fixture.post.id, outcome: 'PUBLISHED', draftPlatforms: ['TIKTOK']
    }]]);
  });

  it('fails a platform PostPeer reported failed, returns its unit and names it in the push', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();
    fixture.clock.advance(4 * 60_000);
    fixture.results.set('TIKTOK', { status: 'FAILED', error: new Error('PostPeer publish to TIKTOK failed: quota') });

    await fixture.checker.checkDueResultsOnce();

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'FAILED', errorMessage: genericFailure });
    expect(fixture.post.status).toBe('FAILED');
    expect(fixture.post.refundedPlatforms).toEqual(['TIKTOK']);
    expect(await fixture.units()).toBe(0);
    expect(fixture.notifyPublishResult.mock.calls).toEqual([[{
      userId: 'free-member', postId: fixture.post.id, outcome: 'FAILED', failedPlatforms: ['TIKTOK']
    }]]);
  });

  it('checks every minute at first, then less often, and fails as unconfirmed after 24 hours with the unit kept', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();
    const nextChecks: string[] = [];
    const scheduleCheck = fixture.platformPublishStore.inProcess.scheduleCheck;
    vi.spyOn(fixture.platformPublishStore.inProcess, 'scheduleCheck').mockImplementation(async (input) => {
      nextChecks.push(input.nextCheckAt);
      return scheduleCheck(input);
    });

    fixture.clock.advance(4 * 60_000);
    await fixture.checker.checkDueResultsOnce();
    expect(nextChecks.at(-1)).toBe(fixture.clock.at(5 * 60_000));
    fixture.clock.advance(16 * 60_000);
    await fixture.checker.checkDueResultsOnce();
    expect(nextChecks.at(-1)).toBe(fixture.clock.at(25 * 60_000));
    expect(fixture.post.status).toBe('PUBLISHING');

    fixture.clock.advance(inProcessResultGiveUpMs);
    await fixture.checker.checkDueResultsOnce();

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'FAILED', errorMessage: unconfirmedMessage });
    expect(fixture.post.status).toBe('FAILED');
    expect(fixture.post.refundedPlatforms).toBeUndefined();
    expect(await fixture.units()).toBe(1);
    expect(fixture.notifyPublishResult.mock.calls).toEqual([[{
      userId: 'free-member', postId: fixture.post.id, outcome: 'FAILED',
      failedPlatforms: ['TIKTOK'], unconfirmedPlatforms: ['TIKTOK']
    }]]);
  });

  it('finishes a platform once when two checks run at the same time', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();
    fixture.clock.advance(4 * 60_000);
    fixture.results.set('TIKTOK', published({ platform: 'TIKTOK', postId: fixture.post.id }, fixture.clock.now()));

    await Promise.all([fixture.checker.checkDueResultsOnce(), fixture.checker.checkDueResultsOnce()]);

    expect(fixture.post.status).toBe('PUBLISHED');
    expect(fixture.notifyPublishResult).toHaveBeenCalledOnce();
    expect(fixture.onPostSettled).toHaveBeenCalledOnce();
  });

  it('tries again later when PostPeer cannot be read', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();
    fixture.clock.advance(4 * 60_000);
    fixture.results.set('TIKTOK', new Error('connection reset'));

    await fixture.checker.checkDueResultsOnce();

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'PUBLISHING' });
    expect((await fixture.platformPublishStore.inProcess.listDueChecks({ now: fixture.clock.at(5 * 60_000), limit: 5 })))
      .toEqual([expect.objectContaining({ providerAttempts: 1, providerNextAttemptAt: fixture.clock.at(5 * 60_000) })]);
    expect(fixture.notifyPublishResult).not.toHaveBeenCalled();
  });

  it('skips an owner being deleted and keeps the platform waiting', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();
    fixture.clock.advance(4 * 60_000);
    fixture.results.set('TIKTOK', published({ platform: 'TIKTOK', postId: fixture.post.id }, fixture.clock.now()));
    const checker = createInProcessPublishResults({
      postStore: fixture.postStore, platformPublishStore: fixture.platformPublishStore,
      checkResult: fixture.publisher.checkResult, notifier: { notifyPublishResult: fixture.notifyPublishResult },
      now: fixture.clock.now,
      assertOwnerActive: async () => { throw new UploadSessionConflictError('ACCOUNT_DELETION_IN_PROGRESS', 'deleting'); }
    });

    await checker.checkDueResultsOnce();

    expect(fixture.publisher.checkResult).not.toHaveBeenCalled();
    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'PUBLISHING' });
    expect(await fixture.platformPublishStore.inProcess.listDueChecks({ now: fixture.clock.now(), limit: 5 })).toEqual([]);
  });

  it('never reads another owner\'s post for a row', async () => {
    const fixture = await createFixture();
    await fixture.publishPost();
    fixture.clock.advance(4 * 60_000);
    const findOwned = vi.spyOn(fixture.postStore, 'findOwned');

    await fixture.checker.checkDueResultsOnce();

    expect(findOwned).toHaveBeenCalledWith({ postId: fixture.post.id, userId: 'free-member' });
  });
});

describe('interrupted in-process publishes', () => {
  afterEach(() => { vi.restoreAllMocks(); });

  // A post a restart stopped mid-publish: claimed, then nothing recorded.
  const createInterrupted = async (platforms: Platform[], claimedAgoMs: number) => {
    const fixture = await createFixture(platforms);
    await fixture.postStore.claimForPublish({ postId: fixture.post.id, expectedRunAt: fixture.clock.now() });
    fixture.post.updatedAt = fixture.clock.at(-claimedAgoMs);
    return fixture;
  };

  it('ends a platform with no provider id as unconfirmed once the post waited past the threshold', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = await createInterrupted(['TIKTOK'], inProcessStalePublishMs + 60_000);

    expect(await fixture.checker.recoverInterruptedOnce()).toEqual({ unhandled: 0 });

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'FAILED', errorMessage: unconfirmedMessage });
    expect(fixture.post.status).toBe('FAILED');
    expect(fixture.post.refundedPlatforms).toBeUndefined();
    expect(await fixture.units()).toBe(1);
    expect(fixture.notifyPublishResult.mock.calls).toEqual([[{
      userId: 'free-member', postId: fixture.post.id, outcome: 'FAILED',
      failedPlatforms: ['TIKTOK'], unconfirmedPlatforms: ['TIKTOK']
    }]]);
    expect(fixture.onPostSettled).toHaveBeenCalledWith(fixture.post.id);

    await fixture.checker.recoverInterruptedOnce();
    expect(fixture.notifyPublishResult).toHaveBeenCalledOnce();
  });

  it('ends a post stuck for more than a day without a late push', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = await createInterrupted(['TIKTOK'], inProcessResultGiveUpMs + 60_000);

    expect(await fixture.checker.recoverInterruptedOnce()).toEqual({ unhandled: 0 });

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'FAILED', errorMessage: unconfirmedMessage });
    expect(fixture.post.status).toBe('FAILED');
    expect(await fixture.units()).toBe(1);
    expect(fixture.notifyPublishResult).not.toHaveBeenCalled();
    expect(fixture.onPostSettled).toHaveBeenCalledWith(fixture.post.id);
  });

  it('never decides a post claimed less than the threshold ago', async () => {
    const fixture = await createInterrupted(['TIKTOK'], inProcessStalePublishMs - 60_000);

    await fixture.checker.recoverInterruptedOnce();

    expect(await fixture.recordFor('TIKTOK')).toBeUndefined();
    expect(fixture.post.status).toBe('PUBLISHING');
    expect(fixture.notifyPublishResult).not.toHaveBeenCalled();
  });

  it('keeps a saved final result and ends only the missing platform', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = await createInterrupted(['TIKTOK', 'YOUTUBE_SHORTS'], inProcessStalePublishMs + 60_000);
    await fixture.platformPublishStore.recordResults({
      postId: fixture.post.id, results: [published({ platform: 'TIKTOK', postId: fixture.post.id }, fixture.clock.at(-20 * 60_000))]
    });

    await fixture.checker.recoverInterruptedOnce();

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'PUBLISHED' });
    expect(await fixture.recordFor('YOUTUBE_SHORTS')).toMatchObject({ status: 'FAILED', errorMessage: unconfirmedMessage });
    expect(fixture.post.status).toBe('PARTIAL_PUBLISHED');
    expect(fixture.notifyPublishResult).toHaveBeenCalledWith({
      userId: 'free-member', postId: fixture.post.id, outcome: 'PARTIAL_PUBLISHED',
      failedPlatforms: ['YOUTUBE_SHORTS'], unconfirmedPlatforms: ['YOUTUBE_SHORTS']
    });
  });

  it('leaves a platform waiting with its PostPeer id to the result check', async () => {
    const fixture = await createInterrupted(['TIKTOK'], inProcessStalePublishMs + 60_000);
    await fixture.platformPublishStore.inProcess.markAccepted({
      postId: fixture.post.id, userId: 'free-member', platform: 'TIKTOK', providerPostId: 'pp-TIKTOK',
      acceptedAt: fixture.clock.at(-16 * 60_000), nextCheckAt: fixture.clock.at(60_000)
    });

    expect(await fixture.checker.recoverInterruptedOnce()).toEqual({ unhandled: 0 });

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'PUBLISHING', providerPostId: 'pp-TIKTOK' });
    expect(fixture.post.status).toBe('PUBLISHING');
  });

  it('never guesses from a state it does not know and leaves it for an operator', async () => {
    const fixture = await createInterrupted(['TIKTOK'], inProcessStalePublishMs + 60_000);
    await fixture.platformPublishStore.provider.ensurePending({
      postId: fixture.post.id, userId: 'free-member', platforms: ['TIKTOK'], nextAttemptAt: fixture.clock.now()
    });

    expect(await fixture.checker.recoverInterruptedOnce()).toEqual({ unhandled: 1 });

    expect(await fixture.recordFor('TIKTOK')).toMatchObject({ status: 'PENDING' });
    expect(fixture.post.status).toBe('PUBLISHING');
    expect(fixture.notifyPublishResult).not.toHaveBeenCalled();
  });

  it('never touches a PostProxy post', async () => {
    const fixture = await createInterrupted(['TIKTOK'], inProcessStalePublishMs + 60_000);
    fixture.post.publishProvider = 'POSTPROXY';

    await fixture.checker.recoverInterruptedOnce();

    expect(await fixture.recordFor('TIKTOK')).toBeUndefined();
    expect(fixture.post.status).toBe('PUBLISHING');
  });

  it('runs both passes from runOnce at most every 30 seconds', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = await createInterrupted(['TIKTOK'], inProcessStalePublishMs + 60_000);
    const listDueChecks = vi.spyOn(fixture.platformPublishStore.inProcess, 'listDueChecks');

    await fixture.checker.runOnce();
    await fixture.checker.runOnce();
    expect(listDueChecks).toHaveBeenCalledOnce();
    expect(fixture.post.status).toBe('FAILED');

    fixture.clock.advance(30_000);
    await fixture.checker.runOnce();
    expect(listDueChecks).toHaveBeenCalledTimes(2);
  });
});
