import { describe, expect, it, vi } from 'vitest';

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { createPostStore, type QueuedPost } from '../posts/postStore.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyCreatePostInput } from './postProxyClient.js';
import { createInMemoryPostProxyPendingDeleteStore, owePostProxyDelete } from './postProxyPendingDeleteStore.js';
import { createPostProxyPublishing, postProxyForbiddenMaxAttempts } from './postProxyPublishing.js';

vi.mock('../../monitoring/sentryMonitoring.js', async (importOriginal) => ({
  ...await importOriginal<typeof import('../../monitoring/sentryMonitoring.js')>(),
  reportMonitoringError: vi.fn()
}));

// PostProxy answers 401 when it refuses our API key; that still pauses every
// call. A 403 to a create never holds back other posts (audit run 4, owner
// check 7): only that post waits with the usual backoff. It fails (and its
// unit goes back) only after five 403s, and only once another group's post
// went through after its first 403; an account-wide refusal of writes fails
// nobody.
const startedAt = '2026-12-03T10:00:00.000Z';
const reconnectRequired = 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED';

const forbidden = (operation: string, limitReached = false) =>
  new PostProxyApiError({ operation, status: 403, kind: 'unauthorized', limitReached });

const createHarness = async (owners: string[] = ['refused', 'other']) => {
  vi.mocked(reportMonitoringError).mockClear();
  let current = new Date(startedAt);
  const now = () => current;
  const advance = (ms: number) => { current = new Date(current.getTime() + ms); };
  const fake = createFakePostProxyClient({ now });
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const notifier = { notifyPublishResult: vi.fn(async () => undefined) };
  const onPauseStarted = vi.fn();
  const pendingDeletes = createInMemoryPostProxyPendingDeleteStore();

  const groupOf: Record<string, string> = {};
  for (const userId of owners) {
    const group = await fake.createProfileGroup({ name: `${userId} set 1`, idempotencyKey: `${userId}-1` });
    await socialConnectionStore.savePostProxyGroup!({ userId, setNumber: 1, groupId: group.id });
    const profile = fake.simulateConnection({ groupId: group.id, platform: 'tiktok', platformId: `tiktok-${userId}` });
    await socialConnectionStore.upsert({
      userId, platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: `tiktok-${userId}`
    });
    groupOf[userId] = group.id;
  }

  // PostProxy refuses the creates of the groups listed here.
  const refusals = new Map<string, () => Error>();
  const createPostNormally = fake.createPost;
  const createPost = vi.spyOn(fake, 'createPost').mockImplementation(async (input: PostProxyCreatePostInput) => {
    const refusal = refusals.get(input.groupId);
    if (refusal) throw refusal();
    return createPostNormally(input);
  });
  const getProfileGroupNormally = fake.getProfileGroup;
  const getProfileGroup = vi.spyOn(fake, 'getProfileGroup');

  const publishing = createPostProxyPublishing({
    client: fake,
    postStore,
    platformPublishStore,
    socialConnectionStore,
    resolveMediaUrl: async (key) => `https://r2.example/${key}?signature=1`,
    notifier,
    assertOwnerActive: async () => undefined,
    runWithOwnerLifetime: async (_ownerId, operation) => operation(),
    pendingDeletes,
    onPauseStarted,
    now
  });

  const createPostProxyPost = async (userId: string) => {
    const [connection] = await socialConnectionStore.listConnections({ userId });
    const result = await postStore.createWithinMonthlyLimit({
      userId,
      caption: 'Shared caption',
      videoS3Key: `uploads/${userId}/clip/video.mp4`,
      platforms: ['TIKTOK'],
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
      platformTargets: { TIKTOK: buildPlatformTarget(connection!) },
      publishProvider: 'POSTPROXY',
      monthlyPostUnitLimit: 100,
      now: now().toISOString()
    });
    if (!result.ok) throw new Error('post not created');
    await platformPublishStore.provider.ensurePending({
      postId: result.post.id, userId, platforms: ['TIKTOK'], nextAttemptAt: now().toISOString(), dueAt: now().toISOString()
    });
    return result.post;
  };

  const rowOf = async (post: QueuedPost) => (await platformPublishStore.provider.listForPost(post.id))[0];
  const resultOf = async (post: QueuedPost) => (await platformPublishStore.listForPostIds([post.id]))[0];
  const storedOf = (post: QueuedPost) => postStore.findOwned({ postId: post.id, userId: post.userId });
  const createCallsFor = (userId: string) =>
    createPost.mock.calls.filter(([input]) => input.groupId === groupOf[userId]).length;
  const expectNobodyPaused = () => {
    expect(publishing.isPaused()).toBe(false);
    expect(publishing.isCreatePaused()).toBe(false);
    expect(onPauseStarted).not.toHaveBeenCalled();
  };
  // Time passes, a member whose group PostProxy accepts posts, and the
  // outbox runs.
  const roundWithOtherPost = async (delayMs: number) => {
    advance(delayMs);
    const post = await createPostProxyPost('other');
    await publishing.sendOutboxOnce();
    expect((await rowOf(post))?.providerPostId).toBeDefined();
    return post;
  };

  return {
    fake, publishing, notifier, onPauseStarted, pendingDeletes, refusals, createPost, getProfileGroup,
    getProfileGroupNormally, groupOf, advance, createPostProxyPost, rowOf, resultOf, storedOf, createCallsFor,
    expectNobodyPaused, roundWithOtherPost
  };
};

const silenceErrors = () => vi.spyOn(console, 'error').mockImplementation(() => undefined);
// The create retries after the first attempt: 30 s, 1, 2 and 5 minutes.
const firstRetryDelays = [30_000, 60_000, 120_000, 300_000];
const tenMinutes = 10 * 60_000;

describe('PostProxy 403 to a create', () => {
  it('fails only the refused member\'s post after five 403s, while other members keep publishing', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost'));
    const refusedPost = await harness.createPostProxyPost('refused');
    const otherPost = await harness.createPostProxyPost('other');

    await harness.publishing.sendOutboxOnce();

    // Same round: the other member's post went out, nothing is paused.
    expect((await harness.rowOf(otherPost))?.providerPostId).toBeDefined();
    harness.expectNobodyPaused();
    // The refused post waits with the usual backoff.
    expect(await harness.rowOf(refusedPost)).toMatchObject({
      status: 'PENDING', providerAttempts: 1, providerNextAttemptAt: '2026-12-03T10:00:30.000Z'
    });

    // Retries at 30 s, 1, 2 and 5 minutes; other members post in between.
    for (const delay of firstRetryDelays) {
      await harness.roundWithOtherPost(delay);
      harness.expectNobodyPaused();
    }
    errors.mockRestore();

    expect(postProxyForbiddenMaxAttempts).toBe(firstRetryDelays.length + 1);
    expect(harness.createCallsFor('refused')).toBe(postProxyForbiddenMaxAttempts);
    // Nothing reached the platform: the member reconnects, the unit goes back.
    expect(await harness.resultOf(refusedPost)).toMatchObject({ status: 'FAILED', errorMessage: reconnectRequired });
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: 'refused', postId: refusedPost.id, outcome: 'FAILED', failedPlatforms: ['TIKTOK']
    });
    // The group is never read to decide.
    expect(harness.getProfileGroup).not.toHaveBeenCalled();
  });

  it('keeps the global pause for a 401: our API key was refused', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.refusals.set(harness.groupOf.refused!, () =>
      new PostProxyApiError({ operation: 'createPost', status: 401, kind: 'unauthorized' }));
    const refusedPost = await harness.createPostProxyPost('refused');

    await harness.publishing.sendOutboxOnce();
    errors.mockRestore();

    expect(harness.publishing.isPaused()).toBe(true);
    expect(harness.onPauseStarted).toHaveBeenCalledExactlyOnceWith({ reason: 'UNAUTHORIZED', resumeInSeconds: 600 });
    // The row is untouched and waits for the key to work again.
    expect(await harness.rowOf(refusedPost)).toMatchObject({ status: 'PENDING', providerAttempts: 0 });
    expect(harness.getProfileGroup).not.toHaveBeenCalled();
  });

  it('pauses nobody when PostProxy refuses the member\'s group outright (its read too), and backs that post off', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.getProfileGroup.mockImplementation(async (groupId) => {
      if (groupId === harness.groupOf.refused) throw forbidden('getProfileGroup');
      return harness.getProfileGroupNormally(groupId);
    });
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost'));
    const refusedPost = await harness.createPostProxyPost('refused');
    const otherPost = await harness.createPostProxyPost('other');

    await harness.publishing.sendOutboxOnce();

    harness.expectNobodyPaused();
    expect((await harness.rowOf(otherPost))?.providerPostId).toBeDefined();
    // It no longer sits first in the outbox: it waits like any other retry.
    expect(await harness.rowOf(refusedPost)).toMatchObject({
      status: 'PENDING', providerAttempts: 1, providerNextAttemptAt: '2026-12-03T10:00:30.000Z'
    });
    // Before its retry is due, every other member keeps publishing.
    harness.advance(10_000);
    const between = await harness.createPostProxyPost('other');
    await harness.publishing.sendOutboxOnce();
    expect((await harness.rowOf(between))?.providerPostId).toBeDefined();
    expect(harness.createCallsFor('refused')).toBe(1);

    harness.advance(20_000);
    for (const delay of [0, ...firstRetryDelays.slice(1)]) {
      await harness.roundWithOtherPost(delay);
      harness.expectNobodyPaused();
    }
    errors.mockRestore();

    expect(harness.createCallsFor('refused')).toBe(postProxyForbiddenMaxAttempts);
    expect(await harness.resultOf(refusedPost)).toMatchObject({ status: 'FAILED', errorMessage: reconnectRequired });
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
  });

  it('fails and refunds nobody when every create is refused with 403 while reads still work, until the 24-hour cap', async () => {
    const harness = await createHarness(['first', 'second', 'third']);
    const errors = silenceErrors();
    for (const groupId of Object.values(harness.groupOf)) harness.refusals.set(groupId, () => forbidden('createPost'));
    const posts = [
      await harness.createPostProxyPost('first'),
      await harness.createPostProxyPost('second'),
      await harness.createPostProxyPost('third')
    ];

    await harness.publishing.sendOutboxOnce();
    harness.expectNobodyPaused();
    for (const post of posts) {
      expect(await harness.rowOf(post)).toMatchObject({
        status: 'PENDING', providerAttempts: 1, providerNextAttemptAt: '2026-12-03T10:00:30.000Z'
      });
    }

    // Every row backs off on its own: 30 s, 1, 2, 5, then 10 minutes.
    let attempts = 1;
    for (const delay of [...firstRetryDelays, ...Array.from({ length: 8 }, () => tenMinutes)]) {
      harness.advance(delay);
      await harness.publishing.sendOutboxOnce();
      attempts += 1;
      harness.expectNobodyPaused();
    }
    for (const post of posts) {
      expect(await harness.rowOf(post)).toMatchObject({ status: 'PENDING', providerAttempts: attempts });
      expect(await harness.storedOf(post)).toMatchObject({ status: 'QUEUED' });
      expect((await harness.storedOf(post))?.refundedPlatforms ?? []).toEqual([]);
    }
    expect(harness.notifier.notifyPublishResult).not.toHaveBeenCalled();
    // The owner hears about it once per post that reached the limit.
    expect(vi.mocked(reportMonitoringError).mock.calls.filter(([error, context]) =>
      context.operation === 'postproxy.forbidden' && (error as Error).message.includes('no other'))).toHaveLength(3);

    // The 24-hour cap still ends them, as before, with the unit returned.
    harness.advance(24 * 60 * 60_000);
    await harness.publishing.sendOutboxOnce();
    errors.mockRestore();
    for (const post of posts) {
      const result = await harness.resultOf(post);
      expect(result).toMatchObject({ status: 'FAILED' });
      expect(result?.errorMessage).not.toBe(reconnectRequired);
      expect(await harness.storedOf(post)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
    }
  });

  it('does not fail a post on its first 403 after earlier unrelated retries', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    // Four timeouts during an outage, then PostProxy refuses this member.
    let calls = 0;
    harness.refusals.set(harness.groupOf.refused!, () => {
      calls += 1;
      return calls <= 4 ? new PostProxyRequestError({ operation: 'createPost', kind: 'timeout' }) : forbidden('createPost');
    });
    const refusedPost = await harness.createPostProxyPost('refused');
    await harness.publishing.sendOutboxOnce();
    for (const delay of firstRetryDelays) await harness.roundWithOtherPost(delay);

    // The fifth attempt was its first 403: it waits.
    expect(await harness.rowOf(refusedPost)).toMatchObject({ status: 'PENDING', providerAttempts: 5 });
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'QUEUED' });

    // Four more 403s, with other members posting in between, and it fails.
    for (let round = 1; round < postProxyForbiddenMaxAttempts; round += 1) {
      expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'QUEUED' });
      await harness.roundWithOtherPost(tenMinutes);
      harness.expectNobodyPaused();
    }
    errors.mockRestore();

    expect(harness.createCallsFor('refused')).toBe(4 + postProxyForbiddenMaxAttempts);
    expect(await harness.resultOf(refusedPost)).toMatchObject({ status: 'FAILED', errorMessage: reconnectRequired });
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
  });

  it('waits until another group\'s post goes through after the first 403 before failing a post', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    // The other member posted before this member was refused: not evidence.
    const earlier = await harness.createPostProxyPost('other');
    await harness.publishing.sendOutboxOnce();
    expect((await harness.rowOf(earlier))?.providerPostId).toBeDefined();
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost'));
    const refusedPost = await harness.createPostProxyPost('refused');

    await harness.publishing.sendOutboxOnce();
    for (const delay of [...firstRetryDelays, tenMinutes, tenMinutes]) {
      harness.advance(delay);
      await harness.publishing.sendOutboxOnce();
    }
    expect(harness.createCallsFor('refused')).toBe(postProxyForbiddenMaxAttempts + 2);
    expect(await harness.rowOf(refusedPost)).toMatchObject({ status: 'PENDING' });
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'QUEUED' });

    // Another member's post goes through while this one waits; its next 403
    // then fails it.
    harness.advance(60_000);
    const later = await harness.createPostProxyPost('other');
    await harness.publishing.sendOutboxOnce();
    expect((await harness.rowOf(later))?.providerPostId).toBeDefined();
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'QUEUED' });
    harness.advance(tenMinutes);
    await harness.publishing.sendOutboxOnce();
    errors.mockRestore();

    expect(await harness.resultOf(refusedPost)).toMatchObject({ status: 'FAILED', errorMessage: reconnectRequired });
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
    harness.expectNobodyPaused();
  });

  it('keeps a post refused for a plan limit waiting without failing it or pausing anyone', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost', true));
    const refusedPost = await harness.createPostProxyPost('refused');
    const otherPost = await harness.createPostProxyPost('other');

    await harness.publishing.sendOutboxOnce();
    for (let round = 0; round < postProxyForbiddenMaxAttempts + 2; round += 1) {
      await harness.roundWithOtherPost(tenMinutes);
    }
    errors.mockRestore();

    expect((await harness.rowOf(otherPost))?.providerPostId).toBeDefined();
    expect(await harness.rowOf(refusedPost)).toMatchObject({
      status: 'PENDING', providerAttempts: postProxyForbiddenMaxAttempts + 3
    });
    harness.expectNobodyPaused();
    // A limit passes; no group read is needed to decide that.
    expect(harness.getProfileGroup).not.toHaveBeenCalled();
  });

  it('checks the result of a post refused with 403 again later, without pausing other members', async () => {
    const harness = await createHarness();
    const refusedPost = await harness.createPostProxyPost('refused');
    const otherPost = await harness.createPostProxyPost('other');
    await harness.publishing.sendOutboxOnce();
    const refusedId = (await harness.rowOf(refusedPost))!.providerPostId!;
    const otherId = (await harness.rowOf(otherPost))!.providerPostId!;
    harness.fake.setPlatformResult(otherId, { platform: 'tiktok', status: 'published' });
    const getPostNormally = harness.fake.getPost;
    vi.spyOn(harness.fake, 'getPost').mockImplementation(async (id, options) => {
      if (id === refusedId) throw forbidden('getPost');
      return getPostNormally(id, options);
    });

    harness.advance(15 * 60_000);
    await harness.publishing.reconcileOnce();

    expect(harness.publishing.isPaused()).toBe(false);
    expect(await harness.resultOf(otherPost)).toMatchObject({ status: 'PUBLISHED' });
    expect(await harness.rowOf(refusedPost)).toMatchObject({
      status: 'PENDING', providerNextAttemptAt: '2026-12-03T10:20:00.000Z'
    });

    // Still refused 72 hours after its time: unconfirmed, and the unit is kept.
    harness.advance(72 * 60 * 60_000);
    await harness.publishing.reconcileOnce();
    expect(await harness.resultOf(refusedPost)).toMatchObject({
      status: 'FAILED', errorMessage: 'Publishing result could not be confirmed. Check the platform before trying again.'
    });
    expect((await harness.storedOf(refusedPost))?.refundedPlatforms ?? []).toEqual([]);
  });

  it('keeps retrying an owed delete refused with 403 without pausing publishing', async () => {
    const harness = await createHarness();
    await owePostProxyDelete(harness.pendingDeletes, {
      providerPostId: 'post_gone', now: startedAt, lastError: 'timeout'
    });
    vi.spyOn(harness.fake, 'deletePost').mockRejectedValueOnce(forbidden('deletePost'));

    await harness.publishing.retryPendingDeletesOnce();

    expect(harness.publishing.isPaused()).toBe(false);
    expect(harness.pendingDeletes.records.get('post_gone')).toMatchObject({ attempts: 1 });
    const otherPost = await harness.createPostProxyPost('other');
    await harness.publishing.sendOutboxOnce();
    expect((await harness.rowOf(otherPost))?.providerPostId).toBeDefined();
  });
});
