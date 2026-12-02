import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { createPostStore, type QueuedPost } from '../posts/postStore.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyApiError, type PostProxyCreatePostInput } from './postProxyClient.js';
import { createInMemoryPostProxyPendingDeleteStore, owePostProxyDelete } from './postProxyPendingDeleteStore.js';
import { createPostProxyPublishing, postProxyForbiddenMaxAttempts } from './postProxyPublishing.js';

// PostProxy answers 401 when it refuses our API key; that still pauses every
// call. A 403 to one member's post must not hold back every other member
// (audit run 4, owner check 7): only that post waits and, if PostProxy keeps
// refusing it, fails.
const startedAt = '2026-12-03T10:00:00.000Z';
const reconnectRequired = 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED';

const forbidden = (operation: string, limitReached = false) =>
  new PostProxyApiError({ operation, status: 403, kind: 'unauthorized', limitReached });

const createHarness = async (owners: string[] = ['refused', 'other']) => {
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

  return {
    fake, publishing, notifier, onPauseStarted, pendingDeletes, refusals, createPost, getProfileGroup, groupOf,
    advance, createPostProxyPost, rowOf, resultOf, storedOf
  };
};

const silenceErrors = () => vi.spyOn(console, 'error').mockImplementation(() => undefined);

describe('PostProxy 403 for one member', () => {
  it('fails only the refused member\'s post after its retries, while other members keep publishing', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost'));
    const refusedPost = await harness.createPostProxyPost('refused');
    const otherPost = await harness.createPostProxyPost('other');

    await harness.publishing.sendOutboxOnce();

    // Same round: the other member's post went out, nothing is paused.
    expect((await harness.rowOf(otherPost))?.providerPostId).toBeDefined();
    expect(harness.publishing.isPaused()).toBe(false);
    expect(harness.publishing.isCreatePaused()).toBe(false);
    expect(harness.onPauseStarted).not.toHaveBeenCalled();
    // The refused post waits with the usual backoff. The same key could read
    // the member's group, so the key itself was not refused.
    expect(await harness.rowOf(refusedPost)).toMatchObject({
      status: 'PENDING', providerAttempts: 1, providerNextAttemptAt: '2026-12-03T10:00:30.000Z'
    });
    expect(harness.getProfileGroup).toHaveBeenCalledOnce();

    // Retries at 30 s, 1, 2 and 5 minutes; a later member still posts in
    // between.
    const delays = [30_000, 60_000, 120_000, 300_000];
    const later = [] as QueuedPost[];
    for (const [index, delay] of delays.entries()) {
      harness.advance(delay);
      later.push(await harness.createPostProxyPost('other'));
      await harness.publishing.sendOutboxOnce();
      expect((await harness.rowOf(later[index]!))?.providerPostId).toBeDefined();
      expect(harness.publishing.isPaused()).toBe(false);
    }
    errors.mockRestore();

    expect(postProxyForbiddenMaxAttempts).toBe(delays.length + 1);
    expect(harness.createPost.mock.calls.filter(([input]) => input.groupId === harness.groupOf.refused))
      .toHaveLength(postProxyForbiddenMaxAttempts);
    // Nothing reached the platform: the member reconnects, the unit goes back.
    expect(await harness.resultOf(refusedPost)).toMatchObject({ status: 'FAILED', errorMessage: reconnectRequired });
    expect(await harness.storedOf(refusedPost)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: 'refused', postId: refusedPost.id, outcome: 'FAILED'
    });
    expect(harness.onPauseStarted).not.toHaveBeenCalled();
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

  it('pauses every call when the same key cannot read the member\'s group either', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost'));
    harness.getProfileGroup.mockRejectedValueOnce(forbidden('getProfileGroup'));
    const refusedPost = await harness.createPostProxyPost('refused');

    await harness.publishing.sendOutboxOnce();
    errors.mockRestore();

    expect(harness.publishing.isPaused()).toBe(true);
    expect(harness.onPauseStarted).toHaveBeenCalledExactlyOnceWith({ reason: 'UNAUTHORIZED', resumeInSeconds: 600 });
    expect(await harness.rowOf(refusedPost)).toMatchObject({ status: 'PENDING', providerAttempts: 0 });
  });

  it('keeps a post refused for a plan limit waiting without failing it or pausing anyone', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost', true));
    const refusedPost = await harness.createPostProxyPost('refused');
    const otherPost = await harness.createPostProxyPost('other');

    await harness.publishing.sendOutboxOnce();
    for (let round = 0; round < postProxyForbiddenMaxAttempts + 2; round += 1) {
      harness.advance(10 * 60_000);
      await harness.publishing.sendOutboxOnce();
    }
    errors.mockRestore();

    expect((await harness.rowOf(otherPost))?.providerPostId).toBeDefined();
    expect(await harness.rowOf(refusedPost)).toMatchObject({
      status: 'PENDING', providerAttempts: postProxyForbiddenMaxAttempts + 3
    });
    expect(harness.publishing.isCreatePaused()).toBe(false);
    expect(harness.onPauseStarted).not.toHaveBeenCalled();
    // A limit passes; no group read is needed to decide that.
    expect(harness.getProfileGroup).not.toHaveBeenCalled();
  });

  it('retries without failing when the group read cannot answer', async () => {
    const harness = await createHarness();
    const errors = silenceErrors();
    harness.refusals.set(harness.groupOf.refused!, () => forbidden('createPost'));
    harness.getProfileGroup.mockRejectedValue(
      new PostProxyApiError({ operation: 'getProfileGroup', status: 503, kind: 'unavailable' }));
    const refusedPost = await harness.createPostProxyPost('refused');

    await harness.publishing.sendOutboxOnce();
    for (let round = 0; round < postProxyForbiddenMaxAttempts + 1; round += 1) {
      harness.advance(10 * 60_000);
      await harness.publishing.sendOutboxOnce();
    }
    errors.mockRestore();

    expect(await harness.rowOf(refusedPost)).toMatchObject({ status: 'PENDING' });
    expect(harness.publishing.isPaused()).toBe(false);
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
