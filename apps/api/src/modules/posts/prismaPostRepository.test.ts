import { describe, expect, it, vi } from 'vitest';

import { createPrismaPostRepository } from './prismaPostRepository.js';
import { withPostRepositoryFixture } from '../../../test/repositoryFixtures.js';

describe('createPrismaPostRepository', () => {
  it.each(['YouTube', ''])('round-trips all four caption overrides, including an explicit empty YouTube description, through existing JSON (%j)', async (youtubeCaption) => {
    const platformSettings = {
      TIKTOK: { publishMode: 'INBOX_DRAFT' as const, caption: 'TikTok' },
      YOUTUBE_SHORTS: { visibility: 'private' as const, caption: youtubeCaption },
      INSTAGRAM_REELS: { shareToFeed: true, caption: 'Instagram' },
      FACEBOOK_REELS: { publishMode: 'PUBLISH' as const, caption: 'Facebook' }
    };
    const platforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'] as const;
    const row = { id: 'captions', userId: 'owner', caption: 'Shared', videoS3Key: 'uploads/owner/v.mp4',
      selectedPlatforms: [...platforms], platformSettings, scheduledAt: null, status: 'QUEUED',
      createdAt: new Date('2026-06-01T00:00:00.000Z') };
    const create = vi.fn().mockResolvedValue(row);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: {
      create, findMany: vi.fn().mockResolvedValue([row])
    } }) });
    const result = await repository.create({ userId: 'owner', caption: row.caption, videoS3Key: row.videoS3Key,
      platforms: [...platforms], platformSettings });
    expect(create.mock.calls[0][0].data.platformSettings).toEqual(platformSettings);
    expect(result.platformSettings).toEqual(platformSettings);
    expect((await repository.list({ userId: 'owner' }))[0].platformSettings).toEqual(platformSettings);
  });

  it('stores the account set a post goes to and reads it back, leaving it out when the column is null', async () => {
    const base = { userId: 'owner', caption: 'Set post', videoS3Key: 'uploads/owner/v.mp4',
      selectedPlatforms: ['TIKTOK'], scheduledAt: null, status: 'QUEUED',
      createdAt: new Date('2026-06-01T00:00:00.000Z') };
    const create = vi.fn().mockResolvedValue({ ...base, id: 'with-set', accountSet: 3 });
    const findMany = vi.fn().mockResolvedValue([{ ...base, id: 'legacy', accountSet: null }]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { create, findMany } }) });
    const created = await repository.create({ userId: 'owner', caption: base.caption, videoS3Key: base.videoS3Key,
      platforms: ['TIKTOK'], accountSet: 3 });
    expect(create.mock.calls[0][0].data.accountSet).toBe(3);
    expect(created.accountSet).toBe(3);
    const [legacy] = await repository.list({ userId: 'owner' });
    expect(legacy).toBeDefined();
    expect('accountSet' in legacy!).toBe(false);

    await repository.create({ userId: 'owner', caption: base.caption, videoS3Key: base.videoS3Key, platforms: ['TIKTOK'] });
    expect('accountSet' in create.mock.calls[1][0].data).toBe(false);
  });

  it('stores the send group of a per-channel post and reads it back, leaving it out when the column is null', async () => {
    const base = { userId: 'owner', caption: 'Group post', videoS3Key: 'uploads/owner/v.mp4',
      selectedPlatforms: ['TIKTOK'], scheduledAt: null, status: 'QUEUED',
      createdAt: new Date('2026-06-01T00:00:00.000Z') };
    const create = vi.fn().mockResolvedValue({ ...base, id: 'grouped', sendGroupId: 'send-1' });
    const findMany = vi.fn().mockResolvedValue([{ ...base, id: 'legacy', sendGroupId: null }]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { create, findMany } }) });
    const created = await repository.create({ userId: 'owner', caption: base.caption, videoS3Key: base.videoS3Key,
      platforms: ['TIKTOK'], sendGroupId: 'send-1' });
    expect(create.mock.calls[0][0].data.sendGroupId).toBe('send-1');
    expect(created.sendGroupId).toBe('send-1');
    const [legacy] = await repository.list({ userId: 'owner' });
    expect(legacy).toBeDefined();
    expect('sendGroupId' in legacy!).toBe(false);

    await repository.create({ userId: 'owner', caption: base.caption, videoS3Key: base.videoS3Key, platforms: ['TIKTOK'] });
    expect('sendGroupId' in create.mock.calls[1][0].data).toBe(false);
  });

  it('reads addon grants inside the quota transaction and rechecks a refunded grant after a conflict', async () => {
    const transactionGrants = { findMany: vi.fn().mockResolvedValueOnce([
      { id: 'grant', postUnitsGranted: 100, aiCaptionsGranted: 50 }
    ]).mockResolvedValue([]) };
    const post = { findFirst: vi.fn().mockResolvedValue(null), findMany: vi.fn().mockResolvedValue([]),
      aggregate: vi.fn().mockResolvedValue({ _sum: { addonPostUnits: 0 } }),
      create: vi.fn().mockRejectedValue(Object.assign(new Error('serialization conflict'), { code: 'P2034' })) };
    const rootGrants = { findMany: vi.fn() };
    const prisma = withPostRepositoryFixture({ post, monthlyAddonPurchase: rootGrants,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) =>
        operation({ post, monthlyAddonPurchase: transactionGrants })) });
    const repository = createPrismaPostRepository({ prisma });
    expect(await repository.createWithinMonthlyLimit({ userId: 'addon-refund', clientRequestId: 'new-post',
      caption: 'Not accepted after refund', videoS3Key: 'uploads/addon-refund/video.mp4', platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 0, includeMonthlyAddons: true, now: '2026-10-21T00:00:00.000Z' }))
      .toEqual({ ok: false });
    expect(transactionGrants.findMany).toHaveBeenCalledTimes(2);
    expect(transactionGrants.findMany).toHaveBeenCalledWith({ where: { userId: 'addon-refund', revoked: false },
      select: { id: true, postUnitsGranted: true, aiCaptionsGranted: true } });
    expect(rootGrants.findMany).not.toHaveBeenCalled();
    expect(post.create).toHaveBeenCalledTimes(1);
  });

  it.each([undefined, true, false])('round-trips historical and explicit Meta AI declarations through Prisma JSON (%s)', async (isAiGenerated) => {
    const aiSetting = isAiGenerated === undefined ? {} : { isAiGenerated };
    const platformSettings = {
      INSTAGRAM_REELS: { shareToFeed: false, ...aiSetting },
      FACEBOOK_REELS: { publishMode: 'PAGE_DRAFT' as const, ...aiSetting }
    };
    const row = {
      id: 'meta-post', userId: 'owner', caption: 'Meta media', videoS3Key: 'uploads/video.mp4',
      selectedPlatforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], platformSettings,
      scheduledAt: null, status: 'QUEUED', createdAt: new Date('2026-06-01T00:00:00.000Z')
    };
    const create = vi.fn().mockResolvedValue(row);
    const findMany = vi.fn().mockResolvedValue([row]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { create, findMany } }) });
    const result = await repository.create({
      userId: 'owner', caption: row.caption, videoS3Key: row.videoS3Key,
      platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], platformSettings
    });
    expect(create.mock.calls[0][0].data.platformSettings).toEqual(platformSettings);
    expect(result.platformSettings).toEqual(platformSettings);
    expect((await repository.list({ userId: 'owner' }))[0].platformSettings).toEqual(platformSettings);
  });

  it('reads only interrupted publishing ids and platforms for startup recovery', async () => {
    const findMany = vi.fn().mockResolvedValue([
      { id: 'post-recovery', selectedPlatforms: ['TIKTOK'] }
    ]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany } }) });
    expect(await repository.listPublishing()).toEqual([
      { id: 'post-recovery', platforms: ['TIKTOK'] }
    ]);
    expect(findMany).toHaveBeenCalledWith({
      // Reminder posts wait for the member, not for startup recovery.
      where: { status: 'PUBLISHING', OR: [{ publishProvider: null }, { publishProvider: { not: 'REMINDER' } }] },
      select: { id: true, selectedPlatforms: true },
      orderBy: { createdAt: 'desc' }
    });
  });

  it.each([0, 1])('conditionally finalizes a still-publishing row (updated=%s)', async (count) => {
    const updateMany = vi.fn().mockResolvedValue({ count });
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { updateMany } }) });
    expect(await repository.finalizeInterruptedPublish({
      postId: 'post-recovery', status: 'PARTIAL_PUBLISHED', publishedAt: '2026-10-05T00:00:00.000Z'
    })).toBe(count === 1);
    expect(updateMany).toHaveBeenCalledWith({
      where: { id: 'post-recovery', status: 'PUBLISHING' },
      data: { status: 'PARTIAL_PUBLISHED', publishedAt: new Date('2026-10-05T00:00:00.000Z') }
    });
  });

  it('counts monthly units with UTC bounds and a minimal Prisma projection', async () => {
    const findMany = vi.fn().mockResolvedValue([
      {
        createdAt: new Date('2026-06-15T10:00:00.000Z'),
        selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS']
      }
    ]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany } }) });

    await expect(
      repository.countMonthlyPostUnits({
        userId: 'seller-usage-query',
        now: '2026-06-30T23:59:59.000Z'
      })
    ).resolves.toBe(2);
    expect(findMany).toHaveBeenCalledWith({
      where: {
        userId: 'seller-usage-query',
        createdAt: {
          gte: new Date('2026-06-01T00:00:00.000Z'),
          lt: new Date('2026-07-01T00:00:00.000Z')
        },
        // A paid month never counts welcome-grant posts (2026-12-10).
        freeWelcome: false,
        // Unit-free reminder posts never count (2026-12-16).
        unitFree: false
      },
      select: { createdAt: true, selectedPlatforms: true, addonPostUnits: true, refundedPlatforms: true }
    });
  });

  // Basic's welcome grant (2026-12-07): units count inside the grant's window,
  // across a month boundary, not in the calendar month.
  it('counts units inside a welcome-grant window when one is given', async () => {
    const findMany = vi.fn().mockResolvedValue([
      { createdAt: new Date('2026-12-25T10:00:00.000Z'), selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS'] },
      { createdAt: new Date('2027-01-03T10:00:00.000Z'), selectedPlatforms: ['TIKTOK', 'INSTAGRAM_REELS'],
        refundedPlatforms: ['INSTAGRAM_REELS'] }
    ]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany } }) });
    const quotaWindow = { start: '2026-12-20T00:00:00.000Z', end: '2027-01-19T00:00:00.000Z' };

    await expect(repository.countMonthlyPostUnits({ userId: 'seller-window', now: '2027-01-05T00:00:00.000Z', quotaWindow }))
      .resolves.toBe(3);
    expect(findMany).toHaveBeenCalledWith({
      where: { userId: 'seller-window', createdAt: { gte: new Date(quotaWindow.start), lt: new Date(quotaWindow.end) }, unitFree: false },
      select: { createdAt: true, selectedPlatforms: true, addonPostUnits: true, refundedPlatforms: true }
    });
  });

  it('creates within a welcome-grant window and refuses once the window has ended', async () => {
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([
        { createdAt: new Date('2026-12-21T00:00:00.000Z'), selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] }
      ]),
      create: vi.fn().mockResolvedValue({ id: 'post-window', userId: 'seller-window', caption: 'Window',
        videoS3Key: 'uploads/seller-window/window.mp4', selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        scheduledAt: null, status: 'QUEUED' as const, publishedAt: null, createdAt: new Date('2027-01-05T00:00:00.000Z') })
    };
    const prisma = {
      post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ post: transactionPost }))
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });
    const quotaWindow = { start: '2026-12-20T00:00:00.000Z', end: '2027-01-19T00:00:00.000Z' };
    const input = { userId: 'seller-window', caption: 'Window', videoS3Key: 'uploads/seller-window/window.mp4',
      monthlyPostUnitLimit: 5, quotaWindow };

    await expect(repository.createWithinMonthlyLimit({ ...input, platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'],
      now: '2027-01-05T00:00:00.000Z' })).resolves.toEqual({ ok: false });
    await expect(repository.createWithinMonthlyLimit({ ...input, platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      now: '2027-01-05T00:00:00.000Z' })).resolves.toMatchObject({ ok: true, created: true });
    expect(transactionPost.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: { userId: 'seller-window', createdAt: { gte: new Date(quotaWindow.start), lt: new Date(quotaWindow.end) }, unitFree: false }
    }));
    // At or after the window's end nothing is left, whatever was used.
    transactionPost.findMany.mockResolvedValue([]);
    await expect(repository.createWithinMonthlyLimit({ ...input, platforms: ['TIKTOK'],
      now: quotaWindow.end })).resolves.toEqual({ ok: false });
    expect(transactionPost.create).toHaveBeenCalledTimes(1);
  });

  it('counts the global queued and publishing backlog in one atomic aggregate statement', async () => {
    const count = vi.fn().mockResolvedValue(5);
    const repository = createPrismaPostRepository({
      prisma: withPostRepositoryFixture({
        post: {
          count
        }
      })
    });

    expect(await repository.countPublishBacklog()).toBe(5);
    expect(count).toHaveBeenCalledOnce();
    expect(count).toHaveBeenCalledWith({
      where: {
        status: { in: ['QUEUED', 'PUBLISHING'] },
        // PostProxy posts are never sent by the in-process publisher.
        publishProvider: null
      }
    });
  });

  it('lists posts for a user from Prisma', async () => {
    const createdAt = new Date('2026-06-01T00:00:00.000Z');
    const scheduledAt = new Date('2026-06-02T10:00:00.000Z');
    const prisma = {
      post: {
        findMany: vi.fn().mockResolvedValue([
          {
            id: 'post-1',
            userId: 'seller-1',
            caption: 'Stored caption',
            videoS3Key: 'uploads/video.mp4',
            selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
            scheduledAt,
            status: 'QUEUED',
            createdAt
          }
        ]),
        create: vi.fn()
      }
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    expect(await repository.list({ userId: 'seller-1' })).toEqual([
      {
        id: 'post-1',
        userId: 'seller-1',
        caption: 'Stored caption',
        videoS3Key: 'uploads/video.mp4',
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        scheduledAt: '2026-06-02T10:00:00.000Z',
        status: 'QUEUED',
        createdAt: '2026-06-01T00:00:00.000Z'
      }
    ]);
    expect(prisma.post.findMany).toHaveBeenCalledWith({
      where: { userId: 'seller-1' },
      orderBy: { createdAt: 'desc' }
    });
  });

  it('lists scheduled posts ordered by publish time for the calendar', async () => {
    const createdAt = new Date('2026-06-01T00:00:00.000Z');
    const scheduledAt = new Date('2026-06-07T11:30:00.000Z');
    const prisma = {
      post: {
        findMany: vi.fn().mockResolvedValue([
          {
            id: 'post-scheduled',
            userId: 'seller-1',
            caption: 'Scheduled caption',
            videoS3Key: 'uploads/scheduled-video.mp4',
            selectedPlatforms: ['TIKTOK'],
            scheduledAt,
            status: 'QUEUED',
            createdAt
          }
        ]),
        create: vi.fn()
      }
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    expect(await repository.list({ userId: 'seller-1', scheduledOnly: true })).toEqual([
      {
        id: 'post-scheduled',
        userId: 'seller-1',
        caption: 'Scheduled caption',
        videoS3Key: 'uploads/scheduled-video.mp4',
        platforms: ['TIKTOK'],
        scheduledAt: '2026-06-07T11:30:00.000Z',
        status: 'QUEUED',
        createdAt: '2026-06-01T00:00:00.000Z'
      }
    ]);
    expect(prisma.post.findMany).toHaveBeenCalledWith({
      where: {
        userId: 'seller-1',
        scheduledAt: {
          not: null
        }
      },
      orderBy: { scheduledAt: 'asc' }
    });
  });

  it('lists one owner\'s reminder posts that wait for the member, newest first', async () => {
    const row = (id: string, createdAt: string) => ({
      id, userId: 'seller-1', caption: id, videoS3Key: `uploads/${id}.mp4`, selectedPlatforms: ['INSTAGRAM_PERSONAL'],
      status: 'PUBLISHING', publishProvider: 'REMINDER', createdAt: new Date(createdAt)
    });
    const findMany = vi.fn().mockResolvedValue([
      row('older', '2026-12-20T00:00:00.000Z'), row('newest', '2026-12-22T00:00:00.000Z'),
      row('middle', '2026-12-21T00:00:00.000Z')
    ]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany } }) });

    const posts = await repository.listWaitingReminders!({ userId: 'seller-1', limit: 2 });

    expect(posts.map((post) => post.id)).toEqual(['newest', 'middle']);
    // The (userId, status) index reads only this owner's few sending posts.
    expect(findMany).toHaveBeenCalledExactlyOnceWith({
      where: { userId: 'seller-1', status: 'PUBLISHING', publishProvider: 'REMINDER' }
    });
  });

  it('lists one owner\'s upcoming posts without ordering or limiting in SQL', async () => {
    const row = (id: string, scheduledAt: string) => ({
      id,
      userId: 'seller-1',
      caption: id,
      videoS3Key: `uploads/${id}.mp4`,
      selectedPlatforms: ['TIKTOK'],
      scheduledAt: new Date(scheduledAt),
      status: 'QUEUED',
      createdAt: new Date('2026-06-01T00:00:00.000Z')
    });
    const findMany = vi.fn().mockResolvedValue([
      row('third', '2026-06-07T12:00:00.000Z'),
      row('first', '2026-06-07T10:00:00.000Z'),
      row('fourth', '2026-06-07T13:00:00.000Z'),
      row('second', '2026-06-07T11:00:00.000Z')
    ]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany } }) });

    const posts = await repository.listUpcoming!({
      userId: 'seller-1', scheduledFrom: '2026-06-07T09:58:00.000Z', limit: 3
    });

    expect(posts.map((post) => post.id)).toEqual(['first', 'second', 'third']);
    expect(posts[0]).toEqual({
      id: 'first',
      userId: 'seller-1',
      caption: 'first',
      videoS3Key: 'uploads/first.mp4',
      platforms: ['TIKTOK'],
      scheduledAt: '2026-06-07T10:00:00.000Z',
      status: 'QUEUED',
      createdAt: '2026-06-01T00:00:00.000Z'
    });
    // ORDER BY + LIMIT could make PostgreSQL walk the global (status,
    // scheduledAt, id) index; the filter alone stays on this owner's rows.
    expect(findMany).toHaveBeenCalledTimes(1);
    expect(findMany).toHaveBeenCalledWith({
      where: {
        userId: 'seller-1',
        status: 'QUEUED',
        scheduledAt: { gte: new Date('2026-06-07T09:58:00.000Z') }
      }
    });
  });

  it('creates queued posts in Prisma', async () => {
    const createdAt = new Date('2026-06-01T00:00:00.000Z');
    const scheduledAt = new Date('2026-06-02T10:00:00.000Z');
    const prisma = {
      post: {
        findMany: vi.fn(),
        create: vi.fn().mockResolvedValue({
          id: 'post-1',
          userId: 'seller-1',
          caption: 'Stored caption',
          videoS3Key: 'uploads/video.mp4',
          coverImageS3Key: 'uploads/cover.jpg',
          coverFrameTimeMs: 1_750,
          selectedPlatforms: ['INSTAGRAM_REELS'],
          scheduledAt,
          status: 'QUEUED',
          createdAt
        })
      }
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    expect(
      await repository.create({
        userId: 'seller-1',
        caption: 'Stored caption',
        videoS3Key: 'uploads/video.mp4',
        coverImageS3Key: 'uploads/cover.jpg',
        coverFrameTimeMs: 1_750,
        platforms: ['INSTAGRAM_REELS'],
        scheduledAt: '2026-06-02T10:00:00.000Z'
      })
    ).toMatchObject({
      id: 'post-1',
      userId: 'seller-1',
      platforms: ['INSTAGRAM_REELS'],
      coverImageS3Key: 'uploads/cover.jpg',
      coverFrameTimeMs: 1_750,
      scheduledAt: '2026-06-02T10:00:00.000Z',
      status: 'QUEUED'
    });
    expect(prisma.post.create).toHaveBeenCalledWith({
      data: {
        userId: 'seller-1',
        caption: 'Stored caption',
        videoS3Key: 'uploads/video.mp4',
        coverImageS3Key: 'uploads/cover.jpg',
        coverFrameTimeMs: 1_750,
        selectedPlatforms: ['INSTAGRAM_REELS'],
        scheduledAt,
        status: 'QUEUED'
      }
    });
  });

  it('stores and reads the display-only thumbnail key', async () => {
    const createdAt = new Date('2026-06-01T00:00:00.000Z');
    const prisma = {
      post: {
        findMany: vi.fn(),
        create: vi.fn().mockResolvedValue({
          id: 'post-thumb',
          userId: 'seller-1',
          caption: 'Stored caption',
          videoS3Key: 'uploads/seller-1/clip/video.mp4',
          thumbnailS3Key: 'uploads/seller-1/thumb/postdee-thumbnail.jpg',
          selectedPlatforms: ['TIKTOK'],
          scheduledAt: null,
          status: 'QUEUED',
          publishedAt: null,
          createdAt
        })
      }
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    const post = await repository.create({
      userId: 'seller-1',
      caption: 'Stored caption',
      videoS3Key: 'uploads/seller-1/clip/video.mp4',
      thumbnailS3Key: 'uploads/seller-1/thumb/postdee-thumbnail.jpg',
      platforms: ['TIKTOK']
    });

    expect(post.thumbnailS3Key).toBe('uploads/seller-1/thumb/postdee-thumbnail.jpg');
    expect(prisma.post.create).toHaveBeenCalledWith({
      data: expect.objectContaining({ thumbnailS3Key: 'uploads/seller-1/thumb/postdee-thumbnail.jpg' })
    });
  });

  it('stores the platform video map as JSON and reads only valid entries back', async () => {
    const createdAt = new Date('2026-06-01T00:00:00.000Z');
    const platformVideoS3Keys = {
      YOUTUBE_SHORTS: 'uploads/seller-1/portrait/portrait.mp4',
      FACEBOOK_REELS: 'uploads/seller-1/portrait/portrait.mp4'
    };
    const row = {
      id: 'post-landscape', userId: 'seller-1', caption: 'Landscape',
      videoS3Key: 'uploads/seller-1/clip/video.mp4', platformVideoS3Keys,
      selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'],
      scheduledAt: null, status: 'QUEUED', publishedAt: null, createdAt
    };
    const prisma = {
      post: {
        create: vi.fn().mockResolvedValue(row),
        findFirst: vi.fn()
          .mockResolvedValueOnce({ ...row, platformVideoS3Keys: { SHOPEE_VIDEO: 'x', FACEBOOK_REELS: '', TIKTOK: 7 } })
          .mockResolvedValueOnce({ ...row, platformVideoS3Keys: null })
      }
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    const post = await repository.create({
      userId: 'seller-1', caption: 'Landscape', videoS3Key: row.videoS3Key, platformVideoS3Keys,
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS']
    });

    expect(prisma.post.create.mock.calls[0][0].data.platformVideoS3Keys).toEqual(platformVideoS3Keys);
    expect(post.platformVideoS3Keys).toEqual(platformVideoS3Keys);
    expect(await repository.findOwned({ postId: row.id, userId: 'seller-1' })).not.toHaveProperty('platformVideoS3Keys');
    expect(await repository.findOwned({ postId: row.id, userId: 'seller-1' })).not.toHaveProperty('platformVideoS3Keys');
  });

  it('does not write the platform video map for a post without one', async () => {
    const create = vi.fn().mockResolvedValue({
      id: 'post-plain', userId: 'seller-1', caption: 'Plain', videoS3Key: 'uploads/seller-1/clip/video.mp4',
      selectedPlatforms: ['TIKTOK'], scheduledAt: null, status: 'QUEUED', publishedAt: null,
      createdAt: new Date('2026-06-01T00:00:00.000Z')
    });
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { create } }) });

    await repository.create({
      userId: 'seller-1', caption: 'Plain', videoS3Key: 'uploads/seller-1/clip/video.mp4',
      platformVideoS3Keys: {}, platforms: ['TIKTOK']
    });

    expect(create.mock.calls[0][0].data).not.toHaveProperty('platformVideoS3Keys');
  });

  it('lists every distinct platform video file of an expired post for media retention', async () => {
    const $queryRaw = vi.fn().mockResolvedValue([{
      id: 'post-old', userId: 'seller-1', videoS3Key: 'uploads/seller-1/clip/video.mp4',
      coverImageS3Key: 'uploads/seller-1/cover/cover.jpg',
      platformVideoS3Keys: {
        YOUTUBE_SHORTS: 'uploads/seller-1/portrait/portrait.mp4',
        INSTAGRAM_REELS: 'uploads/seller-1/compact/compact.mp4',
        FACEBOOK_REELS: 'uploads/seller-1/portrait/portrait.mp4'
      }
    }]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: {}, $queryRaw }) });

    expect(await repository.listExpiredMedia!({ finishedBefore: '2026-06-01T00:00:00.000Z', limit: 10 })).toEqual([{
      postId: 'post-old', userId: 'seller-1', storageKeys: [
        'uploads/seller-1/clip/video.mp4',
        'uploads/seller-1/portrait/portrait.mp4',
        'uploads/seller-1/compact/compact.mp4',
        'uploads/seller-1/cover/cover.jpg'
      ]
    }]);
    const sql = ($queryRaw.mock.calls[0][0] as { sql: string }).sql;
    expect(sql).toContain('p."platformVideoS3Keys"');
    expect(sql).toContain('jsonb_each_text');
  });

  it('claims queued posts with a conditional Prisma update', async () => {
    const prisma = {
      post: {
        findMany: vi.fn(),
        create: vi.fn(),
        updateMany: vi.fn().mockResolvedValue({ count: 1 })
      }
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    expect(
      await repository.claimForPublish({
        postId: 'post-1',
        expectedRunAt: '2026-06-01T01:00:00.000Z'
      })
    ).toBe(true);
    expect(prisma.post.updateMany).toHaveBeenCalledWith({
      where: {
        id: 'post-1',
        status: 'QUEUED',
        OR: [
          { scheduledAt: null },
          { scheduledAt: new Date('2026-06-01T01:00:00.000Z') }
        ],
        // Nobody publishes a reminder post.
        AND: [{ OR: [{ publishProvider: null }, { publishProvider: { not: 'REMINDER' } }] }]
      },
      data: { status: 'PUBLISHING' }
    });
  });

  it('does not claim posts that are no longer queued', async () => {
    const prisma = {
      post: {
        findMany: vi.fn(),
        create: vi.fn(),
        updateMany: vi.fn().mockResolvedValue({ count: 0 })
      }
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    expect(
      await repository.claimForPublish({
        postId: 'post-1',
        expectedRunAt: '2026-06-01T01:00:00.000Z'
      })
    ).toBe(false);
  });

  it('checks monthly units and creates inside a serializable transaction', async () => {
    const createdAt = new Date('2026-06-15T10:00:00.000Z');
    const createdPost = {
      id: 'post-atomic',
      userId: 'seller-atomic',
      caption: 'Atomic post',
      videoS3Key: 'uploads/seller-atomic/atomic.mp4',
      selectedPlatforms: ['TIKTOK'] as const,
      scheduledAt: null,
      status: 'QUEUED' as const,
      publishedAt: null,
      createdAt
    };
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockResolvedValue(createdPost)
    };
    const prisma = {
      post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) =>
        operation({ post: transactionPost })
      )
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    await expect(
      repository.createWithinMonthlyLimit({
        userId: 'seller-atomic',
        clientRequestId: 'atomic-request',
        caption: 'Atomic post',
        videoS3Key: 'uploads/seller-atomic/atomic.mp4',
        platforms: ['TIKTOK'],
        monthlyPostUnitLimit: 3,
        now: '2026-06-15T10:00:00.000Z'
      })
    ).resolves.toEqual({
      ok: true,
      created: true,
      post: expect.objectContaining({ id: 'post-atomic', platforms: ['TIKTOK'] })
    });
    expect(prisma.$transaction).toHaveBeenCalledWith(expect.any(Function), {
      isolationLevel: 'Serializable'
    });
    expect(transactionPost.findMany).toHaveBeenCalledWith({
      where: {
        userId: 'seller-atomic',
        createdAt: {
          gte: new Date('2026-06-01T00:00:00.000Z'),
          lt: new Date('2026-07-01T00:00:00.000Z')
        },
        // A paid month never counts welcome-grant posts (2026-12-10).
        freeWelcome: false,
        // Unit-free reminder posts never count (2026-12-16).
        unitFree: false
      },
      select: { createdAt: true, selectedPlatforms: true, addonPostUnits: true, refundedPlatforms: true }
    });
  });

  it('returns an idempotent replay before quota counting in the same serializable transaction', async () => {
    const persisted = {
      id: 'post_idem_existing',
      userId: 'seller-replay',
      caption: 'Original intent',
      videoS3Key: 'uploads/seller-replay/original.mp4',
      mediaContentFingerprint: 'a'.repeat(64),
      selectedPlatforms: ['TIKTOK'] as const,
      scheduledAt: null,
      status: 'QUEUED' as const,
      publishedAt: null,
      createdAt: new Date('2026-06-15T09:00:00.000Z')
    };
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(persisted),
      findMany: vi.fn(),
      create: vi.fn()
    };
    const prisma = {
      post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) =>
        operation({ post: transactionPost })
      )
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    await expect(
      repository.createWithinMonthlyLimit({
        userId: persisted.userId,
        clientRequestId: 'same-request',
        caption: persisted.caption,
        videoS3Key: 'uploads/seller-replay/retry-upload.mp4',
        mediaContentFingerprint: persisted.mediaContentFingerprint,
        platforms: ['TIKTOK'],
        monthlyPostUnitLimit: 0,
        now: '2026-06-15T10:00:00.000Z'
      })
    ).resolves.toMatchObject({
      ok: true,
      created: false,
      post: {
        id: persisted.id,
        userId: persisted.userId,
        caption: persisted.caption,
        platforms: ['TIKTOK'],
        createdAt: persisted.createdAt.toISOString()
      }
    });
    expect(transactionPost.findMany).not.toHaveBeenCalled();
    expect(transactionPost.create).not.toHaveBeenCalled();
  });

  it('retries a duplicate-key race and then returns the committed idempotent post', async () => {
    const persisted = {
      id: 'post_idem_race_winner',
      userId: 'seller-idempotent-race',
      caption: 'One durable post',
      videoS3Key: 'uploads/seller-idempotent-race/original.mp4',
      mediaContentFingerprint: 'a'.repeat(64),
      selectedPlatforms: ['TIKTOK'] as const,
      scheduledAt: null,
      status: 'QUEUED' as const,
      publishedAt: null,
      createdAt: new Date('2026-06-15T09:00:00.000Z')
    };
    const firstPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockRejectedValue(Object.assign(new Error('duplicate'), { code: 'P2002' }))
    };
    const secondPost = {
      findFirst: vi.fn().mockResolvedValue(persisted),
      findMany: vi.fn(),
      create: vi.fn()
    };
    const prisma = {
      post: firstPost,
      $transaction: vi
        .fn()
        .mockImplementationOnce((operation: (client: unknown) => Promise<unknown>) =>
          operation({ post: firstPost })
        )
        .mockImplementationOnce((operation: (client: unknown) => Promise<unknown>) =>
          operation({ post: secondPost })
        )
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    await expect(
      repository.createWithinMonthlyLimit({
        userId: persisted.userId,
        clientRequestId: 'same-race',
        caption: persisted.caption,
        videoS3Key: 'uploads/seller-idempotent-race/retry.mp4',
        mediaContentFingerprint: persisted.mediaContentFingerprint,
        platforms: ['TIKTOK'],
        monthlyPostUnitLimit: 3,
        now: '2026-06-15T10:00:00.000Z'
      })
    ).resolves.toMatchObject({ ok: true, created: false });
    expect(prisma.$transaction).toHaveBeenCalledTimes(2);
    expect(secondPost.findMany).not.toHaveBeenCalled();
  });

  it('retries a Prisma write conflict before rechecking quota', async () => {
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([
        {
          id: 'existing',
          userId: 'seller-race',
          caption: 'Existing',
          videoS3Key: 'uploads/existing.mp4',
          selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
          scheduledAt: null,
          status: 'QUEUED',
          publishedAt: null,
          createdAt: new Date('2026-06-15T09:00:00.000Z')
        }
      ]),
      create: vi.fn()
    };
    const conflict = Object.assign(new Error('write conflict'), { code: 'P2034' });
    const prisma = {
      post: transactionPost,
      $transaction: vi
        .fn()
        .mockRejectedValueOnce(conflict)
        .mockImplementationOnce((operation: (client: unknown) => Promise<unknown>) =>
          operation({ post: transactionPost })
        )
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    await expect(
      repository.createWithinMonthlyLimit({
        userId: 'seller-race',
        clientRequestId: 'race-request',
        caption: 'Lost race',
        videoS3Key: 'uploads/lost.mp4',
        platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'],
        monthlyPostUnitLimit: 3,
        now: '2026-06-15T10:00:00.000Z'
      })
    ).resolves.toEqual({ ok: false });
    expect(prisma.$transaction).toHaveBeenCalledTimes(2);
    expect(transactionPost.create).not.toHaveBeenCalled();
  });

  it('retries a raw-query serialization conflict (P2010 40001) like a write conflict', async () => {
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([
        {
          id: 'existing',
          userId: 'seller-race',
          caption: 'Existing',
          videoS3Key: 'uploads/existing.mp4',
          selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
          scheduledAt: null,
          status: 'QUEUED',
          publishedAt: null,
          createdAt: new Date('2026-06-15T09:00:00.000Z')
        }
      ]),
      create: vi.fn()
    };
    // A released-file claim's raw SELECT ... FOR UPDATE reports PostgreSQL's
    // serialization failure through P2010 (audit run-4, ก6 review).
    const conflict = Object.assign(new Error('raw serialization conflict'), { code: 'P2010', meta: { code: '40001' } });
    const prisma = {
      post: transactionPost,
      $transaction: vi
        .fn()
        .mockRejectedValueOnce(conflict)
        .mockImplementationOnce((operation: (client: unknown) => Promise<unknown>) =>
          operation({ post: transactionPost })
        )
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    await expect(
      repository.createWithinMonthlyLimit({
        userId: 'seller-race',
        clientRequestId: 'race-request',
        caption: 'Lost race',
        videoS3Key: 'uploads/lost.mp4',
        platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'],
        monthlyPostUnitLimit: 3,
        now: '2026-06-15T10:00:00.000Z'
      })
    ).resolves.toEqual({ ok: false });
    expect(prisma.$transaction).toHaveBeenCalledTimes(2);
    expect(transactionPost.create).not.toHaveBeenCalled();
  });

  it('creates an unlimited (null limit) post without counting monthly units or taking an add-on unit', async () => {
    const createdPost = { id: 'post-unlimited', userId: 'seller-business', caption: 'Unlimited', videoS3Key: 'uploads/b.mp4',
      selectedPlatforms: ['TIKTOK'] as const, scheduledAt: null, status: 'QUEUED' as const, publishedAt: null,
      createdAt: new Date('2026-06-15T10:00:00.000Z') };
    const transactionPost = { findFirst: vi.fn().mockResolvedValue(null), findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockResolvedValue(createdPost) };
    const prisma = { post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ post: transactionPost })) };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });
    await expect(repository.createWithinMonthlyLimit({ userId: 'seller-business', caption: 'Unlimited',
      videoS3Key: 'uploads/b.mp4', platforms: ['TIKTOK'], monthlyPostUnitLimit: null, now: '2026-06-15T10:00:00.000Z' }))
      .resolves.toMatchObject({ ok: true, created: true });
    expect(transactionPost.findMany).not.toHaveBeenCalled();
    expect(transactionPost.create.mock.calls[0][0].data).not.toHaveProperty('addonPostUnits');
  });

  it('reads the posts of one owner for the daily per-platform limit by every time column, without a full post read', async () => {
    const rows = [
      { id: 'scheduled', selectedPlatforms: ['TIKTOK'], platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
        platformTargets: { TIKTOK: { accountId: 'acct', connectedAt: '2026-06-01T00:00:00.000Z' } },
        scheduledAt: new Date('2026-06-15T12:00:00.000Z'), status: 'QUEUED', publishedAt: null,
        createdAt: new Date('2026-06-10T00:00:00.000Z'), updatedAt: new Date('2026-06-10T00:00:00.000Z'),
        publishProvider: 'POSTPROXY', refundedPlatforms: ['TIKTOK'] },
      { id: 'unreadable', selectedPlatforms: ['TIKTOK'], platformSettings: { TIKTOK: { publishMode: 'NOPE' } },
        platformTargets: { other: true }, scheduledAt: null, status: 'DRAFT', publishedAt: null,
        createdAt: new Date('2026-06-15T00:00:00.000Z'), updatedAt: new Date('2026-06-15T00:00:00.000Z'),
        publishProvider: null, refundedPlatforms: [] }
    ];
    const findMany = vi.fn().mockResolvedValue(rows);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany } }) });
    const from = '2026-06-14T00:00:00.000Z';
    const to = '2026-06-16T00:00:00.000Z';
    expect(await repository.listForPlatformDailyLimit!({ userId: 'owner', from, to })).toEqual([
      { id: 'scheduled', platforms: ['TIKTOK'], status: 'QUEUED', createdAt: '2026-06-10T00:00:00.000Z',
        platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
        platformTargets: { TIKTOK: { accountId: 'acct', connectedAt: '2026-06-01T00:00:00.000Z' } },
        scheduledAt: '2026-06-15T12:00:00.000Z', updatedAt: '2026-06-10T00:00:00.000Z',
        publishProvider: 'POSTPROXY', refundedPlatforms: ['TIKTOK'] },
      // A stored value the check cannot read is left out, never thrown.
      { id: 'unreadable', platforms: ['TIKTOK'], status: 'QUEUED', createdAt: '2026-06-15T00:00:00.000Z',
        updatedAt: '2026-06-15T00:00:00.000Z' }
    ]);
    const range = { gte: new Date(from), lte: new Date(to) };
    expect(findMany).toHaveBeenCalledWith({
      where: { userId: 'owner', AND: [{ OR: [
        { scheduledAt: range }, { publishedAt: range }, { updatedAt: range }, { createdAt: range },
        { scheduledAt: null, status: { in: ['DRAFT', 'QUEUED', 'PUBLISHING'] } }
      ] }] },
      select: { id: true, selectedPlatforms: true, platformSettings: true, platformTargets: true, scheduledAt: true,
        status: true, publishedAt: true, createdAt: true, updatedAt: true, publishProvider: true, refundedPlatforms: true }
    });
  });
});
