import { describe, expect, it, vi } from 'vitest';

import { readPublicFirstComment, readPublicFirstCommentStatus } from './firstCommentCheckStore.js';
import { createPrismaFirstCommentCheckStore } from './prismaFirstCommentCheckStore.js';
import { createPrismaPlatformPublishRepository } from './prismaPlatformPublishRepository.js';

const at = (iso: string) => new Date(iso);

describe('Prisma first comment check store', () => {
  it('lists due rows through the check time index, earliest first', async () => {
    const findMany = vi.fn().mockResolvedValue([
      {
        postId: 'post-1', platform: 'TIKTOK', status: 'PUBLISHED', providerPostId: 'pp-1',
        providerAcceptedAt: at('2026-12-18T09:59:00.000Z'), publishedAt: at('2026-12-18T10:00:00.000Z'),
        deliveryProvider: null, firstCommentState: 'PIN_REQUESTED', firstCommentCheckAt: at('2026-12-18T10:25:00.000Z'),
        firstCommentChecks: 1, firstCommentProviderId: 'cmt-1', post: { userId: 'seller' }
      },
      {
        postId: 'post-2', platform: 'THREADS', status: 'FAILED', providerPostId: null, providerAcceptedAt: null,
        publishedAt: null, deliveryProvider: 'TIKTOK', firstCommentState: 'SOMETHING_NEW',
        firstCommentCheckAt: at('2026-12-18T10:30:00.000Z'), firstCommentChecks: 0, firstCommentProviderId: null,
        post: { userId: 'seller' }
      }
    ]);
    const store = createPrismaFirstCommentCheckStore({ findMany, updateMany: vi.fn() });

    await expect(store.listDue({ now: '2026-12-18T11:00:00.000Z', limit: 25 })).resolves.toEqual([
      {
        postId: 'post-1', userId: 'seller', platform: 'TIKTOK', status: 'PUBLISHED', providerPostId: 'pp-1',
        providerAcceptedAt: '2026-12-18T09:59:00.000Z', publishedAt: '2026-12-18T10:00:00.000Z',
        state: 'PIN_REQUESTED', checkAt: '2026-12-18T10:25:00.000Z', checks: 1, commentId: 'cmt-1'
      },
      {
        postId: 'post-2', userId: 'seller', platform: 'THREADS', status: 'FAILED', deliveryProvider: 'TIKTOK',
        state: 'UNCHECKED', checkAt: '2026-12-18T10:30:00.000Z', checks: 0
      }
    ]);
    expect(findMany).toHaveBeenCalledWith({
      where: { firstCommentCheckAt: { lte: at('2026-12-18T11:00:00.000Z') } },
      orderBy: { firstCommentCheckAt: 'asc' },
      take: 25,
      select: expect.objectContaining({ firstCommentState: true, firstCommentCheckAt: true, post: { select: { userId: true } } })
    });
    // Never the comment text: the select names no such column.
    expect(Object.keys(findMany.mock.calls[0]![0].select)).not.toContain('firstComment');
  });

  it('claims and finishes a row only while it is still at the expected check time', async () => {
    const updateMany = vi.fn().mockResolvedValueOnce({ count: 1 }).mockResolvedValueOnce({ count: 0 })
      .mockResolvedValueOnce({ count: 1 }).mockResolvedValueOnce({ count: 1 });
    const store = createPrismaFirstCommentCheckStore({ findMany: vi.fn(), updateMany });

    await expect(store.claim({
      postId: 'post-1', platform: 'INSTAGRAM_REELS', expectedCheckAt: '2026-12-18T10:05:00.000Z',
      leaseUntil: '2026-12-18T10:15:00.000Z'
    })).resolves.toBe(true);
    await expect(store.claim({
      postId: 'post-1', platform: 'INSTAGRAM_REELS', expectedCheckAt: '2026-12-18T10:05:00.000Z',
      leaseUntil: '2026-12-18T10:15:00.000Z'
    })).resolves.toBe(false);
    expect(updateMany).toHaveBeenNthCalledWith(1, {
      where: { postId: 'post-1', platform: 'INSTAGRAM_REELS', firstCommentCheckAt: at('2026-12-18T10:05:00.000Z') },
      data: { firstCommentCheckAt: at('2026-12-18T10:15:00.000Z') }
    });

    await expect(store.finish({
      postId: 'post-1', platform: 'INSTAGRAM_REELS', expectedCheckAt: '2026-12-18T10:15:00.000Z',
      state: 'CHECKING', checkAt: '2026-12-18T10:20:00.000Z', checks: 1, now: '2026-12-18T10:05:01.000Z'
    })).resolves.toBe(true);
    expect(updateMany).toHaveBeenNthCalledWith(3, {
      where: { postId: 'post-1', platform: 'INSTAGRAM_REELS', firstCommentCheckAt: at('2026-12-18T10:15:00.000Z') },
      data: {
        firstCommentState: 'CHECKING', firstCommentCheckAt: at('2026-12-18T10:20:00.000Z'), firstCommentChecks: 1,
        firstCommentUpdatedAt: at('2026-12-18T10:05:01.000Z')
      }
    });
    await store.finish({
      postId: 'post-1', platform: 'INSTAGRAM_REELS', expectedCheckAt: '2026-12-18T10:30:00.000Z',
      state: 'POSTED', checks: 2, commentId: 'cmt-9', now: '2026-12-18T10:20:01.000Z'
    });
    expect(updateMany).toHaveBeenNthCalledWith(4, expect.objectContaining({
      data: {
        firstCommentState: 'POSTED', firstCommentCheckAt: null, firstCommentChecks: 2, firstCommentProviderId: 'cmt-9',
        firstCommentUpdatedAt: at('2026-12-18T10:20:01.000Z')
      }
    }));
  });

  it('starts the check in the same write that records a published PostProxy row', async () => {
    const updateMany = vi.fn().mockResolvedValue({ count: 1 });
    const repository = createPrismaPlatformPublishRepository({
      prisma: { platformPublish: {
        upsert: vi.fn(), findMany: vi.fn(), createMany: vi.fn(), findFirst: vi.fn(), updateMany, deleteMany: vi.fn()
      } }
    });

    await repository.provider!.complete({
      postId: 'post-1', platform: 'THREADS', expectedProviderPostId: 'pp-1',
      outcome: {
        status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: '2026-12-18T10:00:00.000Z',
        firstComment: { checkAt: '2026-12-18T10:05:00.000Z', now: '2026-12-18T10:00:02.000Z' }
      }
    });
    await repository.provider!.complete({
      postId: 'post-2', platform: 'THREADS',
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: '2026-12-18T10:00:00.000Z' }
    });

    expect(updateMany.mock.calls[0]![0].data).toMatchObject({
      status: 'PUBLISHED', firstCommentState: 'CHECKING', firstCommentCheckAt: at('2026-12-18T10:05:00.000Z'),
      firstCommentChecks: 0, firstCommentUpdatedAt: at('2026-12-18T10:00:02.000Z')
    });
    expect(updateMany.mock.calls[1]![0].data).not.toHaveProperty('firstCommentState');
  });

  it('reads the state back with the platform results and maps it for members', async () => {
    const row = (platform: string, status: string, firstCommentState: string | null) => ({
      postId: 'post-1', platform, status, externalPostId: null, providerPostId: null, deliveryOutcome: null,
      errorMessage: null, publishedAt: null, views: 0, likes: 0, firstCommentState
    });
    const repository = createPrismaPlatformPublishRepository({
      prisma: { platformPublish: {
        upsert: vi.fn(),
        findMany: vi.fn().mockResolvedValue([
          row('TIKTOK', 'PUBLISHED', 'PIN_REQUESTED'), row('THREADS', 'PUBLISHED', 'bogus'), row('INSTAGRAM_REELS', 'PUBLISHED', null)
        ])
      } } as never
    });
    const results = await repository.listForPostIds(['post-1']);
    expect(results.map((result) => result.firstCommentState)).toEqual(['PIN_REQUESTED', undefined, undefined]);

    expect(readPublicFirstCommentStatus('CHECKING')).toBe('WAITING');
    expect(readPublicFirstCommentStatus('PIN_REQUESTED')).toBe('POSTED');
    expect(readPublicFirstCommentStatus('UNCHECKED')).toBeUndefined();
    expect(readPublicFirstComment({ status: 'PUBLISHED', firstCommentState: 'PINNED' })).toEqual({ firstComment: { status: 'PINNED' } });
    expect(readPublicFirstComment({ status: 'PUBLISHED', firstCommentState: 'UNCHECKED' })).toEqual({});
    expect(readPublicFirstComment({ status: 'FAILED', firstCommentState: 'NOT_POSTED' })).toEqual({});
    expect(readPublicFirstComment({ status: 'PUBLISHED' })).toEqual({});
  });
});
