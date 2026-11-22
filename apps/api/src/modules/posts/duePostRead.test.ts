import { describe, expect, it, vi, type Mock } from 'vitest';
import { withPostRepositoryFixture } from '../../../test/repositoryFixtures.js';
import { createPostStore, maxDuePostsPerPoll } from './postStore.js';
import { createPrismaPostRepository, type PrismaPostClient } from './prismaPostRepository.js';

const scheduledAt = '2026-10-24T00:00:00.000Z';
const dueRow = (id: string, schedule: string | null = scheduledAt) => ({
  id, userId: 'owner', caption: 'Due post', videoS3Key: `uploads/owner/${id}.mp4`,
  coverImageS3Key: null, coverFrameTimeMs: null, selectedPlatforms: ['TIKTOK'],
  platformSettings: null, platformTargets: null, scheduledAt: schedule ? new Date(schedule) : null,
  status: 'QUEUED', publishedAt: null, createdAt: new Date('2026-10-23T00:00:00.000Z')
});
const nowIso = '2026-10-24T01:00:00.000Z';
const now = new Date(nowIso);
const publishFields = {
  id: true, userId: true, caption: true, videoS3Key: true, coverImageS3Key: true,
  coverFrameTimeMs: true, selectedPlatforms: true, platformSettings: true,
  platformTargets: true, scheduledAt: true, status: true, publishedAt: true, createdAt: true
};
const repositoryWith = (findMany: Mock) => createPrismaPostRepository({
  prisma: withPostRepositoryFixture({ post: { findMany: findMany as unknown as PrismaPostClient['post']['findMany'] } })
});

// Both reads follow the (status, scheduledAt, id) index, so a poll touches
// only due rows and never walks the post history (2026-11-17 load test).
describe('due post read for the publish scheduler', () => {
  it('reads post-now posts first, then due scheduled posts in schedule order, with only the publish fields', async () => {
    const findMany = vi.fn()
      .mockResolvedValueOnce([dueRow('now-1', null)])
      .mockResolvedValueOnce([dueRow('due-1')]);

    const due = await repositoryWith(findMany).listDue({ now: nowIso });

    expect(due.map((post) => post.id)).toEqual(['now-1', 'due-1']);
    expect(due[1]).toEqual(expect.objectContaining({ platforms: ['TIKTOK'], status: 'QUEUED', scheduledAt }));
    expect(findMany).toHaveBeenCalledTimes(2);
    // Post-now rows all lack a schedule time, so this is id order; spelling it
    // as (scheduledAt, id) is what lets PostgreSQL follow the index.
    expect(findMany).toHaveBeenNthCalledWith(1, {
      // PostProxy holds the schedule of its own posts: never read them here.
      where: { status: 'QUEUED', publishProvider: null, scheduledAt: null },
      orderBy: [{ scheduledAt: 'asc' }, { id: 'asc' }],
      take: maxDuePostsPerPoll,
      select: publishFields
    });
    expect(findMany).toHaveBeenNthCalledWith(2, {
      where: { status: 'QUEUED', publishProvider: null, scheduledAt: { lte: now } },
      orderBy: [{ scheduledAt: 'asc' }, { id: 'asc' }],
      take: maxDuePostsPerPoll - 1,
      select: publishFields
    });
  });

  it('skips the scheduled read when post-now posts fill the batch', async () => {
    const findMany = vi.fn().mockResolvedValueOnce([dueRow('now-1', null), dueRow('now-2', null)]);

    const due = await repositoryWith(findMany).listDue({ now: nowIso, limit: 2 });

    expect(due.map((post) => post.id)).toEqual(['now-1', 'now-2']);
    expect(findMany).toHaveBeenCalledOnce();
  });

  it('honours a smaller explicit batch size', async () => {
    const findMany = vi.fn().mockResolvedValue([]);

    await repositoryWith(findMany).listDue({ now: nowIso, limit: 5 });

    expect(findMany).toHaveBeenNthCalledWith(1, expect.objectContaining({ take: 5 }));
    expect(findMany).toHaveBeenNthCalledWith(2, expect.objectContaining({ take: 5 }));
  });

  it('resumes after a post-now post: the rest of the post-now posts, then scheduled posts from the start', async () => {
    const findMany = vi.fn().mockResolvedValue([]);

    await repositoryWith(findMany).listDue({ now: nowIso, after: { id: 'now-2' } });

    expect(findMany).toHaveBeenNthCalledWith(1, expect.objectContaining({
      where: { status: 'QUEUED', publishProvider: null, scheduledAt: null, id: { gt: 'now-2' } },
      orderBy: [{ scheduledAt: 'asc' }, { id: 'asc' }]
    }));
    expect(findMany).toHaveBeenNthCalledWith(2, expect.objectContaining({
      where: { status: 'QUEUED', publishProvider: null, scheduledAt: { lte: now } },
      orderBy: [{ scheduledAt: 'asc' }, { id: 'asc' }]
    }));
  });

  it('resumes inside the scheduled posts after the last one tried, without rereading post-now posts', async () => {
    const findMany = vi.fn().mockResolvedValue([dueRow('due-8')]);

    const due = await repositoryWith(findMany).listDue({ now: nowIso, after: { id: 'due-7', scheduledAt } });

    expect(due.map((post) => post.id)).toEqual(['due-8']);
    expect(findMany).toHaveBeenCalledExactlyOnceWith({
      where: {
        status: 'QUEUED',
        publishProvider: null,
        // gte keeps the read on the index range; the OR skips the rows at the
        // cursor time that were already tried (same time, smaller or equal id).
        scheduledAt: { gte: new Date(scheduledAt), lte: now },
        OR: [{ scheduledAt: { gt: new Date(scheduledAt) } }, { id: { gt: 'due-7' } }]
      },
      orderBy: [{ scheduledAt: 'asc' }, { id: 'asc' }],
      take: maxDuePostsPerPoll,
      select: publishFields
    });
  });

  it('claims in one UPDATE ... RETURNING and reports whether the row was still scheduled', async () => {
    const $queryRaw = vi.fn()
      .mockResolvedValueOnce([{ scheduledAt: new Date('2026-10-24T00:00:00.000Z') }])
      .mockResolvedValueOnce([{ scheduledAt: null }])
      .mockResolvedValueOnce([]);
    const prisma = withPostRepositoryFixture({ post: {} });
    const repository = createPrismaPostRepository({ prisma: { ...prisma, $queryRaw } as typeof prisma });
    const input = { postId: 'post-1', expectedRunAt: '2026-10-24T00:00:00.000Z' };

    await expect(repository.claimForPublishWithSchedule(input)).resolves.toBe('scheduled');
    await expect(repository.claimForPublishWithSchedule(input)).resolves.toBe('immediate');
    await expect(repository.claimForPublishWithSchedule(input)).resolves.toBeUndefined();

    expect($queryRaw).toHaveBeenCalledTimes(3);
    const sql = String($queryRaw.mock.calls[0]![0].strings.join('?'));
    expect(sql).toMatch(/UPDATE "Post"/);
    expect(sql).toMatch(/"scheduledAt" IS NULL OR "scheduledAt" = timezone\('UTC'/);
    expect(sql).toMatch(/RETURNING "scheduledAt"/);
    expect($queryRaw.mock.calls[0]![0].values).toEqual(['post-1', '2026-10-24T00:00:00.000Z']);
  });

  it('bounds the in-memory store the same way', async () => {
    const store = createPostStore();
    for (let index = 0; index < maxDuePostsPerPoll + 3; index += 1) {
      await store.create({
        userId: `owner-${index}`, caption: `Post ${index}`, videoS3Key: `uploads/owner-${index}/v.mp4`,
        platforms: ['TIKTOK']
      });
    }

    expect(await store.listDue({ now: '2099-01-01T00:00:00.000Z' })).toHaveLength(maxDuePostsPerPoll);
    expect(await store.listDue({ now: '2099-01-01T00:00:00.000Z', limit: 2 })).toHaveLength(2);
  });

  it('resumes the in-memory store after the last post tried, in insertion order', async () => {
    const store = createPostStore();
    const created = [];
    for (let index = 0; index < 4; index += 1) {
      created.push(await store.create({
        userId: `owner-${index}`, caption: `Post ${index}`, videoS3Key: `uploads/owner-${index}/v.mp4`,
        platforms: ['TIKTOK']
      }));
    }

    const rest = await store.listDue({ now: '2099-01-01T00:00:00.000Z', after: { id: created[1]!.id } });

    expect(rest.map((post) => post.id)).toEqual([created[2]!.id, created[3]!.id]);
  });
});
