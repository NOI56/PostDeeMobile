import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

import type { DuePost } from './postStore.js';
import { createPrismaPostRepository, type PrismaPostClient } from './prismaPostRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Due post DB tests require the dedicated loopback fixture on port 55441');
  }
}

// The read is global across owners and other suites share this database, so
// the checks walk the whole due list and then look at this fixture's rows.
describe.skipIf(!databaseUrl).sequential('due post read on real PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } } });
  const repository = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const userId = `due-fixture-${randomUUID()}`;
  // Far in the past, so other suites' scheduled rows are not due at this time.
  const now = '2001-03-01T00:00:00.000Z';
  const ids: Record<string, string> = {};

  const createPost = async (name: string, status: 'QUEUED' | 'PUBLISHED', scheduledAt: string | null, id?: string) => {
    const post = await prisma.post.create({
      data: {
        ...(id ? { id } : {}),
        userId, caption: `Due fixture ${name}`, videoS3Key: `uploads/${userId}/${name}.mp4`,
        selectedPlatforms: ['TIKTOK'], status, ...(scheduledAt ? { scheduledAt: new Date(scheduledAt) } : {})
      }
    });
    ids[name] = post.id;
  };

  const walk = async (limit: number) => {
    const seen: DuePost[] = [];
    let after: { id: string; scheduledAt?: string } | undefined;
    for (let call = 0; call < 10_000; call += 1) {
      const batch = await repository.listDue({ now, limit, ...(after ? { after } : {}) });
      seen.push(...batch);
      if (batch.length < limit) return seen;
      const last = batch[batch.length - 1]!;
      after = { id: last.id, ...(last.scheduledAt ? { scheduledAt: last.scheduledAt } : {}) };
    }
    throw new Error('Due list did not end');
  };

  beforeAll(async () => {
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    // Lowercase letters and digits sort the same under every database locale.
    const suffix = randomUUID().replaceAll('-', '');
    await createPost('nowB', 'QUEUED', null, `dueb${suffix}`);
    await createPost('nowA', 'QUEUED', null, `duea${suffix}`);
    await createPost('late', 'QUEUED', '2001-02-02T00:00:00.000Z');
    // Two posts at the same time: ties go by id.
    await createPost('tieB', 'QUEUED', '2001-02-01T00:00:00.000Z', `duetieb${suffix}`);
    await createPost('tieA', 'QUEUED', '2001-02-01T00:00:00.000Z', `duetiea${suffix}`);
    await createPost('early', 'QUEUED', '2001-01-01T00:00:00.000Z');
    await createPost('exactlyNow', 'QUEUED', now);
    await createPost('future', 'QUEUED', '2001-06-01T00:00:00.000Z');
    await createPost('sentNow', 'PUBLISHED', null);
    await createPost('sentScheduled', 'PUBLISHED', '2001-01-15T00:00:00.000Z');
  });

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: userId } });
    await prisma.$disconnect();
  });

  it.each([1, 2, 3, 50])('visits every due post exactly once in order with batches of %i', async (limit) => {
    const seen = await walk(limit);

    const mine = seen.filter((post) => post.userId === userId).map((post) => post.id);
    expect(mine).toEqual([
      ids.nowA, ids.nowB, ids.early, ids.tieA, ids.tieB, ids.late, ids.exactlyNow
    ]);
    expect(new Set(seen.map((post) => post.id)).size).toBe(seen.length);
    expect(seen.every((post) => post.status === 'QUEUED')).toBe(true);
    // For every owner: post-now posts first, then scheduled posts by time.
    const firstScheduled = seen.findIndex((post) => post.scheduledAt);
    const scheduled = firstScheduled < 0 ? [] : seen.slice(firstScheduled);
    expect(scheduled.every((post) => post.scheduledAt)).toBe(true);
    const times = scheduled.map((post) => Date.parse(post.scheduledAt!));
    expect(times).toEqual([...times].sort((left, right) => left - right));
    expect(times.every((time) => time <= Date.parse(now))).toBe(true);
  });

  it('resumes after a post scheduled at a tied time without repeating or skipping its twin', async () => {
    const firstOfTie = await prisma.post.findUniqueOrThrow({ where: { id: ids.tieA! } });

    const rest = await repository.listDue({
      now, after: { id: firstOfTie.id, scheduledAt: firstOfTie.scheduledAt!.toISOString() }
    });

    const mine = rest.filter((post) => post.userId === userId).map((post) => post.id);
    expect(mine).toEqual([ids.tieB, ids.late, ids.exactlyNow]);
  });
});
