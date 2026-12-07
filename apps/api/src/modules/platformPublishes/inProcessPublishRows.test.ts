import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from './platformPublishStore.js';
import { createPrismaPlatformPublishRepository } from './prismaPlatformPublishRepository.js';

// The in-process publisher's waiting rows (PostPeer, the free plan) reuse
// the PostProxy outbox columns. PostProxy's outbox, result checks, webhooks,
// schedule guard and settle sweep must never read or change one, and the
// in-process checks must never touch a PostProxy row.

const now = '2026-12-08T03:00:00.000Z';
const later = '2026-12-09T03:00:00.000Z';

const createStoreWithBothKinds = async () => {
  const store = createInMemoryPlatformPublishStore();
  await store.inProcess.markAccepted({
    postId: 'free-post', userId: 'free-member', platform: 'TIKTOK', providerPostId: 'shared-id',
    acceptedAt: now, nextCheckAt: now
  });
  await store.provider.ensurePending({
    postId: 'paid-post', userId: 'paid-member', platforms: ['TIKTOK'], nextAttemptAt: now
  });
  await store.provider.markAccepted({
    postId: 'paid-post', platform: 'TIKTOK', generation: 0, providerPostId: 'postproxy-id',
    acceptedAt: now, nextCheckAt: now, dueAt: now
  });
  return store;
};

describe('in-process waiting rows next to the PostProxy outbox (memory store)', () => {
  it('are invisible to every PostProxy read', async () => {
    const store = await createStoreWithBothKinds();
    const { provider } = store;

    expect(await provider.listOutbox({ now: later, limit: 10 })).toEqual([]);
    expect((await provider.listResultChecks({ now: later, limit: 10 })).map((row) => row.postId)).toEqual(['paid-post']);
    expect(await provider.listOverdueOutbox({ dueBefore: later, limit: 10 })).toEqual([]);
    expect(await provider.listTikTokOutbox({ now: later, limit: 10 })).toEqual([]);
    expect(await provider.listTikTokResultChecks({ now: later, limit: 10 })).toEqual([]);
    expect(await provider.findByProviderPostId('shared-id')).toBeUndefined();
    expect(await provider.listForPost('free-post')).toEqual([]);
    expect(await provider.listGuardOwners({ now, dueBefore: later, limit: 10 })).toEqual(['paid-member']);
    expect(await provider.listOwnerWaitingRows({ userId: 'free-member' })).toEqual([]);
  });

  it('are never changed by a PostProxy write', async () => {
    const store = await createStoreWithBothKinds();
    const { provider } = store;
    const key = { postId: 'free-post', platform: 'TIKTOK' as const };

    expect(await provider.markAccepted({
      ...key, generation: 0, providerPostId: 'other', acceptedAt: now, nextCheckAt: now, dueAt: now
    })).toBe(false);
    expect(await provider.scheduleRetry({ ...key, generation: 0, attempts: 1, nextAttemptAt: later })).toBe(false);
    expect(await provider.scheduleResultCheck({ ...key, providerPostId: 'shared-id', nextCheckAt: later })).toBe(false);
    expect(await provider.complete({
      ...key, expectedProviderPostId: 'shared-id', outcome: { status: 'FAILED', errorMessage: 'x' }
    })).toBe(false);
    expect(await provider.deletePending({ ...key })).toBe(false);
    expect(await provider.requeue({ ...key, expectedProviderPostId: 'shared-id', nextAttemptAt: later })).toBe(false);

    expect(await store.listForPostIds(['free-post'])).toEqual([expect.objectContaining({
      status: 'PUBLISHING', providerPostId: 'shared-id'
    })]);
    expect((await store.inProcess.listDueChecks({ now, limit: 10 })).map((row) => row.postId)).toEqual(['free-post']);
  });

  it('never read or change a PostProxy row', async () => {
    const store = await createStoreWithBothKinds();
    const paidKey = { postId: 'paid-post', platform: 'TIKTOK' as const };

    expect((await store.inProcess.listDueChecks({ now: later, limit: 10 })).map((row) => row.postId)).toEqual(['free-post']);
    expect(await store.inProcess.markAccepted({
      ...paidKey, userId: 'paid-member', providerPostId: 'x', acceptedAt: now, nextCheckAt: now
    })).toBe(false);
    expect(await store.inProcess.scheduleCheck({ ...paidKey, providerPostId: 'postproxy-id', attempts: 1, nextCheckAt: later }))
      .toBe(false);
    expect(await store.inProcess.complete({
      ...paidKey, providerPostId: 'postproxy-id', outcome: { status: 'FAILED', errorMessage: 'x' }
    })).toBe(false);
    expect(await store.inProcess.failUnconfirmed({ ...paidKey, errorMessage: 'x' })).toBe(false);

    expect(await store.listForPostIds(['paid-post'])).toEqual([expect.objectContaining({
      status: 'PENDING', providerPostId: 'postproxy-id'
    })]);
  });

  it('finish once, by compare-and-set on the saved provider id', async () => {
    const store = await createStoreWithBothKinds();
    const key = { postId: 'free-post', platform: 'TIKTOK' as const };
    const outcome = { status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const, publishedAt: now };

    expect(await store.inProcess.complete({ ...key, providerPostId: 'wrong-id', outcome })).toBe(false);
    expect(await store.inProcess.complete({ ...key, providerPostId: 'shared-id', outcome })).toBe(true);
    expect(await store.inProcess.complete({ ...key, providerPostId: 'shared-id', outcome })).toBe(false);
    expect(await store.inProcess.failUnconfirmed({ ...key, errorMessage: 'x' })).toBe(false);
    expect(await store.inProcess.listDueChecks({ now: later, limit: 10 })).toEqual([]);
  });
});

describe('in-process waiting rows in the database repository', () => {
  const createRepository = () => {
    const platformPublish = {
      upsert: vi.fn(async () => ({})),
      findMany: vi.fn(async () => [] as never[]),
      findFirst: vi.fn(async () => null),
      createMany: vi.fn(async () => ({ count: 0 })),
      updateMany: vi.fn(async () => ({ count: 1 })),
      deleteMany: vi.fn(async () => ({ count: 0 }))
    };
    const repository = createPrismaPlatformPublishRepository({
      prisma: { platformPublish, $queryRaw: vi.fn(async () => []) } as never
    });
    return { repository, platformPublish };
  };
  type Call = [{ where: Record<string, unknown> }];
  const whereOf = (mock: { mock: { calls: unknown[][] } }, index = 0) => (mock.mock.calls[index] as Call)[0].where;

  it('reads only PUBLISHING rows of posts without a publishProvider', async () => {
    const { repository, platformPublish } = createRepository();

    await repository.inProcess!.listDueChecks({ now, limit: 5 });

    expect(whereOf(platformPublish.findMany)).toEqual({
      status: 'PUBLISHING', providerPostId: { not: null }, providerNextAttemptAt: { lte: new Date(now) },
      deliveryProvider: null, post: { status: 'PUBLISHING', publishProvider: null }
    });
  });

  it('writes only PUBLISHING rows that hold the expected provider id', async () => {
    const { repository, platformPublish } = createRepository();
    const key = { postId: 'free-post', platform: 'TIKTOK' as const, providerPostId: 'pp-1' };

    await repository.inProcess!.scheduleCheck({ ...key, attempts: 2, nextCheckAt: later });
    await repository.inProcess!.complete({ ...key, outcome: { status: 'FAILED', errorMessage: 'x' }, refundable: true });
    await repository.inProcess!.markAccepted({
      postId: 'free-post', userId: 'free-member', platform: 'TIKTOK', providerPostId: 'pp-1', acceptedAt: now, nextCheckAt: later
    });
    await repository.inProcess!.failUnconfirmed({ postId: 'free-post', platform: 'TIKTOK', errorMessage: 'x' });

    const waiting = { postId: 'free-post', platform: 'TIKTOK', status: 'PUBLISHING', deliveryProvider: null };
    expect(whereOf(platformPublish.updateMany, 0)).toEqual({ ...waiting, providerPostId: 'pp-1' });
    expect(whereOf(platformPublish.updateMany, 1)).toEqual({ ...waiting, providerPostId: 'pp-1' });
    expect(whereOf(platformPublish.updateMany, 2)).toEqual({ ...waiting, providerPostId: null });
    expect(whereOf(platformPublish.updateMany, 3)).toEqual({ ...waiting, providerPostId: null });
    expect(platformPublish.updateMany.mock.calls[1]).toEqual([expect.objectContaining({
      data: expect.objectContaining({ status: 'FAILED', providerRefundable: true, providerNextAttemptAt: null })
    })]);
  });

  it('keeps every PostProxy outbox read on PENDING rows of PostProxy posts', async () => {
    const { repository, platformPublish } = createRepository();
    const provider = repository.provider!;

    await provider.listOutbox({ now, limit: 5 });
    await provider.listResultChecks({ now, limit: 5 });
    await provider.listOverdueOutbox({ dueBefore: now, limit: 5 });
    await provider.listTikTokOutbox({ now, limit: 5 });
    await provider.listTikTokResultChecks({ now, limit: 5 });
    await provider.listOwnerWaitingRows({ userId: 'paid-member' });
    await provider.findByProviderPostId('pp-1');

    for (let index = 0; index < 6; index += 1) {
      const where = whereOf(platformPublish.findMany, index);
      expect(where.status).toBe('PENDING');
      expect(where.post).toEqual(expect.objectContaining({ publishProvider: 'POSTPROXY' }));
    }
    expect(whereOf(platformPublish.findFirst).post).toEqual({ publishProvider: 'POSTPROXY' });
  });
});
