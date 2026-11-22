import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createUserActivityTracker } from './userActivityTracker.js';
import { createUserStore } from './userStore.js';
import { createPrismaUserRepository } from './prismaUserRepository.js';
import { withOwnerLifecycleFixture } from '../../../test/ownerLifecycleFixture.js';

const at = (iso: string) => new Date(iso);

const createTrackedApp = (tracker: ReturnType<typeof createUserActivityTracker>, userId = 'seller-a') => {
  const app = express();
  app.use((_request, response, next) => {
    response.locals.authUser = { id: userId, provider: 'mock' };
    next();
  });
  app.use(tracker.middleware);
  app.get('/ping', (_request, response) => {
    response.json({ ok: true });
  });
  return app;
};

describe('createUserActivityTracker', () => {
  it('writes on the first request of a UTC day only, then again the next day', async () => {
    let current = at('2026-11-22T00:00:01.000Z');
    const recordActivity = vi.fn().mockResolvedValue(true);
    const tracker = createUserActivityTracker({ recordActivity, now: () => current });
    const app = createTrackedApp(tracker);

    await request(app).get('/ping').expect(200);
    await vi.waitFor(() => expect(recordActivity).toHaveBeenCalledTimes(1));
    expect(recordActivity).toHaveBeenCalledWith('seller-a', at('2026-11-22T00:00:01.000Z'));

    current = at('2026-11-22T23:59:59.000Z');
    await request(app).get('/ping').expect(200);
    await tracker.record('seller-a');
    expect(recordActivity).toHaveBeenCalledTimes(1);

    current = at('2026-11-23T00:00:00.000Z');
    await request(app).get('/ping').expect(200);
    await vi.waitFor(() => expect(recordActivity).toHaveBeenCalledTimes(2));
    expect(recordActivity).toHaveBeenLastCalledWith('seller-a', at('2026-11-23T00:00:00.000Z'));
  });

  it('never fails the request when the write fails, reports it and retries later', async () => {
    const reportError = vi.fn();
    const recordActivity = vi.fn()
      .mockRejectedValueOnce(new Error('database unavailable'))
      .mockResolvedValue(true);
    const tracker = createUserActivityTracker({
      recordActivity,
      reportError,
      now: () => at('2026-11-22T08:00:00.000Z')
    });
    const app = createTrackedApp(tracker);

    const response = await request(app).get('/ping');
    expect(response.status).toBe(200);
    expect(response.body).toEqual({ ok: true });
    await vi.waitFor(() => expect(reportError).toHaveBeenCalledWith(expect.any(Error), { operation: 'users.activity' }));

    await request(app).get('/ping').expect(200);
    await vi.waitFor(() => expect(recordActivity).toHaveBeenCalledTimes(2));
  });

  it('writes once for concurrent requests and skips accounts being deleted', async () => {
    const recordActivity = vi.fn().mockResolvedValue(true);
    const active = new Set(['seller-a']);
    const tracker = createUserActivityTracker({
      recordActivity,
      isOwnerActive: (userId) => active.has(userId),
      now: () => at('2026-11-22T08:00:00.000Z')
    });

    await Promise.all([tracker.record('seller-a'), tracker.record('seller-a')]);
    await tracker.record('seller-deleting');

    expect(recordActivity).toHaveBeenCalledTimes(1);
    expect(recordActivity).toHaveBeenCalledWith('seller-a', expect.any(Date));
  });

  it('keeps the cache bounded', async () => {
    const recordActivity = vi.fn().mockResolvedValue(true);
    const tracker = createUserActivityTracker({
      recordActivity,
      maxCachedUsers: 2,
      now: () => at('2026-11-22T08:00:00.000Z')
    });

    await tracker.record('a');
    await tracker.record('b');
    await tracker.record('c');
    // The cache was cleared when it filled up, so `a` is written again.
    await tracker.record('a');

    expect(recordActivity.mock.calls.map(([userId]) => userId)).toEqual(['a', 'b', 'c', 'a']);
  });

  it('does not track requests without a signed-in user', async () => {
    const recordActivity = vi.fn().mockResolvedValue(true);
    const tracker = createUserActivityTracker({ recordActivity });
    const app = express();
    app.use(tracker.middleware);
    app.get('/ping', (_request, response) => {
      response.json({ ok: true });
    });

    await request(app).get('/ping').expect(200);

    expect(recordActivity).not.toHaveBeenCalled();
  });
});

describe('recordActivity in user stores', () => {
  it('memory store writes once per UTC day and never creates a user', async () => {
    const store = createUserStore();
    await expect(store.recordActivity!('missing', at('2026-11-22T08:00:00.000Z'))).resolves.toBe(false);
    await expect(store.exists('missing')).resolves.toBe(false);

    await store.ensure({ id: 'seller-a', provider: 'mock' });
    await expect(store.recordActivity!('seller-a', at('2026-11-22T08:00:00.000Z'))).resolves.toBe(true);
    await expect(store.recordActivity!('seller-a', at('2026-11-22T20:00:00.000Z'))).resolves.toBe(false);
    await expect(store.recordActivity!('seller-a', at('2026-11-23T00:00:00.000Z'))).resolves.toBe(true);

    await store.deleteAllForUser!('seller-a');
    await expect(store.recordActivity!('seller-a', at('2026-11-24T00:00:00.000Z'))).resolves.toBe(false);
    await expect(store.exists('seller-a')).resolves.toBe(false);
  });

  it('Prisma repository uses a conditional update for the current UTC day', async () => {
    const prisma = {
      user: {
        findUnique: vi.fn(),
        updateMany: vi.fn().mockResolvedValueOnce({ count: 1 }).mockResolvedValueOnce({ count: 0 }),
        upsert: vi.fn()
      }
    };
    const repository = createPrismaUserRepository({ prisma: withOwnerLifecycleFixture(prisma) });

    await expect(repository.recordActivity!('seller-a', at('2026-11-22T08:30:00.000Z'))).resolves.toBe(true);
    await expect(repository.recordActivity!('seller-a', at('2026-11-22T09:00:00.000Z'))).resolves.toBe(false);

    expect(prisma.user.updateMany).toHaveBeenNthCalledWith(1, {
      where: {
        id: 'seller-a',
        OR: [{ lastActiveAt: null }, { lastActiveAt: { lt: at('2026-11-22T00:00:00.000Z') } }]
      },
      data: { lastActiveAt: at('2026-11-22T08:30:00.000Z') }
    });
    expect(prisma.user.upsert).not.toHaveBeenCalled();
  });
});
