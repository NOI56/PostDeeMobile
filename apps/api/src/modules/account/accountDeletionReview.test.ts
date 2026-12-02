import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { withOwnerLifecycleFixture } from '../../../test/ownerLifecycleFixture.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import {
  createPrismaUploadSessionRepository,
  type PrismaUploadSessionClient
} from '../uploads/prismaUploadSessionRepository.js';
import type { UploadOwnerStatus } from '../uploads/uploadSessionStore.js';
import { releaseStaleOwnerOperations } from './ownerOperationReview.js';

type OperationRow = { id: string; ownerId: string; startedAt: Date };
type StaleWhere = { ownerId?: string; startedAt: { lt: Date } };

// A Prisma-shaped database double: the owner marker comes from the shared
// lifecycle fixture, operation rows keep their start time like the real table.
const createFixture = ({ maxWaitMs = 2000 } = {}) => {
  const userId = 'firebase-review-owner';
  const rows = new Map<string, OperationRow>();
  let ownerStatus: (ownerId: string) => Promise<UploadOwnerStatus> = async () => 'ACTIVE';
  const olderThan = (row: OperationRow, where: StaleWhere) =>
    (where.ownerId === undefined || row.ownerId === where.ownerId) && row.startedAt < where.startedAt.lt;
  const managedOwnerOperation = {
    create: vi.fn(async ({ data }: { data: OperationRow }) => { rows.set(data.id, { ...data }); return data; }),
    count: vi.fn(async ({ where }: { where: { ownerId: string } }) =>
      [...rows.values()].filter((row) => row.ownerId === where.ownerId).length),
    deleteMany: vi.fn(async ({ where }: { where: { ownerId: string; id: string } | { ownerId: string; startedAt: { lt: Date } } }) => {
      const removed = [...rows.values()].filter((row) =>
        'id' in where ? row.ownerId === where.ownerId && row.id === where.id : olderThan(row, where));
      for (const row of removed) rows.delete(row.id);
      return { count: removed.length };
    }),
    findMany: vi.fn(async ({ where }: { where: StaleWhere }) => Promise.all([...rows.values()]
      .filter((row) => olderThan(row, where))
      .sort((left, right) => left.startedAt.getTime() - right.startedAt.getTime())
      .map(async (row) => ({ ownerId: row.ownerId, startedAt: row.startedAt, owner: { status: await ownerStatus(row.ownerId) } }))))
  };
  const deleteUser = vi.fn(async () => ({ count: 1 }));
  const prisma = withOwnerLifecycleFixture({
    user: {
      deleteMany: deleteUser,
      upsert: vi.fn(async ({ create }: { create: { id: string; firebaseUid: string; email: string } }) =>
        ({ ...create, createdAt: new Date(), updatedAt: new Date() })),
      updateMany: vi.fn(async () => ({ count: 1 }))
    },
    managedOwnerOperation
  });
  ownerStatus = async (ownerId) => (await prisma.managedUploadOwner.findUnique({ where: { ownerId } }))?.status ?? 'ACTIVE';
  const uploadSessionStore = createPrismaUploadSessionRepository({
    prisma: prisma as unknown as PrismaUploadSessionClient,
    ownerOperationOptions: { maxWaitMs, pollIntervalMs: 5 }
  });
  const deleteIdentity = vi.fn(async () => undefined);
  const app = createApp({
    config: readServerConfig({ AUTH_PROVIDER: 'firebase', FIREBASE_PROJECT_ID: 'postdee-test', FIREBASE_AUTH_DELETE_ENABLED: 'true' }),
    firebaseVerifier: { verifyIdToken: vi.fn(async () => ({
      id: userId, provider: 'firebase' as const, authenticatedAtSeconds: Math.floor(Date.now() / 1000)
    })) },
    prisma: prisma as never,
    uploadSessionStore,
    socialConnectionStore: createInMemorySocialConnectionStore(),
    accountIdentityDeleter: { deleteIdentity },
    videoStorage: { supportsOwnerCleanup: true, createUpload: vi.fn(), createDownloadAccess: vi.fn(),
      deleteVideo: vi.fn(async () => undefined), deleteAllVideosForOwner: vi.fn(async () => undefined) }
  });
  const seedOperation = async (id: string, minutesAgo: number) => {
    await prisma.managedUploadOwner.upsert({ where: { ownerId: userId }, create: { ownerId: userId, status: 'ACTIVE' }, update: {} });
    rows.set(id, { id, ownerId: userId, startedAt: new Date(Date.now() - minutesAgo * 60_000) });
  };
  const marker = () => prisma.managedUploadOwner.findUnique({ where: { ownerId: userId } });
  const as = <T extends request.Test>(call: T) => call.set('authorization', 'Bearer firebase-token');
  return {
    userId, rows, prisma, managedOwnerOperation, uploadSessionStore, deleteUser, deleteIdentity, seedOperation, marker,
    remove: () => as(request(app).delete('/account')),
    ready: () => as(request(app).get('/account/deletion-readiness')),
    write: () => as(request(app).post('/templates').send({ title: 'After review', body: 'Account still works' }))
  };
};

const needsReview = { status: 'error', code: 'ACCOUNT_DELETION_NEEDS_REVIEW' };

describe('account deletion with stale owner operations', () => {
  afterEach(() => vi.restoreAllMocks());

  it('answers ACCOUNT_DELETION_NEEDS_REVIEW, seals nothing and keeps the account usable', async () => {
    const logged = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = createFixture();
    await fixture.seedOperation('stuck-refresh', 180);

    const readiness = await fixture.ready().expect(409);
    expect(readiness.body).toMatchObject(needsReview);
    const response = await fixture.remove().expect(409);
    expect(response.body).toEqual({
      ...needsReview,
      message: 'Account deletion needs a quick check by support. Your account keeps working; please contact support to finish the deletion.'
    });

    expect(await fixture.marker()).toMatchObject({ status: 'ACTIVE' });
    expect((await fixture.marker())?.deletionAuthorizedAt ?? undefined).toBeUndefined();
    expect(fixture.deleteUser).not.toHaveBeenCalled();
    expect(fixture.deleteIdentity).not.toHaveBeenCalled();
    expect(fixture.rows.has('stuck-refresh')).toBe(true);
    await fixture.write().expect(201);
    // Codes and counts only: never the owner id.
    expect(logged).toHaveBeenCalledWith('Account deletion needs review', {
      code: 'ACCOUNT_DELETION_NEEDS_REVIEW', staleOperations: 1, oldestAgeMinutes: expect.any(Number), ownerState: 'ACTIVE'
    });
    // The clock is read in whole seconds.
    expect(logged.mock.calls[0][1]).toHaveProperty('oldestAgeMinutes', expect.toSatisfy((age: number) => age === 179 || age === 180));
    expect(JSON.stringify(logged.mock.calls)).not.toContain(fixture.userId);
  });

  it('keeps draining fresh in-flight work exactly as before', async () => {
    const fixture = createFixture();
    let finish!: () => void;
    const gate = new Promise<void>((resolve) => { finish = resolve; });
    let started!: () => void;
    const running = new Promise<void>((resolve) => { started = resolve; });
    const work = fixture.uploadSessionStore.runWithOwnerLifetime(fixture.userId, async () => { started(); await gate; });
    await running;
    expect(fixture.rows.size).toBe(1);

    const deletion = fixture.remove().then((response) => response);
    await vi.waitFor(async () => expect((await fixture.marker())?.status).toBe('DELETING'));
    expect(fixture.deleteUser).not.toHaveBeenCalled();
    finish();
    await work;
    const response = await deletion;
    expect(response.status).toBe(200);
    expect(fixture.deleteUser).toHaveBeenCalledOnce();
    expect(fixture.rows.size).toBe(0);
  });

  it('still answers ACCOUNT_WRITE_DRAIN_FAILED when fresh work does not finish in time', async () => {
    const fixture = createFixture({ maxWaitMs: 50 });
    await fixture.seedOperation('running-publish', 5);
    const response = await fixture.remove().expect(503);
    expect(response.body.code).toBe('ACCOUNT_WRITE_DRAIN_FAILED');
    expect((await fixture.marker())?.status).toBe('DELETING');
  });

  it('tells an owner sealed before this check to contact support, and finishes after an operator release', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = createFixture();
    // Stuck before this fix: authorized and sealed, blocked only by an old row.
    await fixture.uploadSessionStore.authorizeOwnerDeletion(fixture.userId, new Date(Date.now() - 3 * 86_400_000).toISOString());
    await fixture.seedOperation('stuck-from-last-week', 3 * 24 * 60);
    const deletionRuns = vi.mocked(fixture.prisma.managedOwnerDeletionRun.create);

    const response = await fixture.remove().expect(409);
    expect(response.body).toEqual({
      ...needsReview, message: 'Account deletion needs a quick check by support. Please contact support to finish the deletion.'
    });
    expect((await fixture.ready().expect(409)).body.code).toBe('ACCOUNT_DELETION_NEEDS_REVIEW');
    expect(deletionRuns).not.toHaveBeenCalled();
    expect(fixture.deleteUser).not.toHaveBeenCalled();

    await expect(releaseStaleOwnerOperations(fixture.managedOwnerOperation, {
      ownerId: fixture.userId, now: new Date(), olderThanMinutes: 120
    })).resolves.toBe(1);
    await fixture.remove().expect(200);
    expect(fixture.deleteUser).toHaveBeenCalledOnce();
    expect((await fixture.marker())?.status).toBe('DELETED');
  });

  it('seals nothing when the stale-operation check itself fails', async () => {
    const fixture = createFixture();
    fixture.managedOwnerOperation.findMany.mockRejectedValueOnce(new Error('database unavailable'));
    const response = await fixture.remove().expect(503);
    expect(response.body.code).toBe('ACCOUNT_WRITE_DRAIN_FAILED');
    expect((await fixture.marker())?.status ?? 'ACTIVE').toBe('ACTIVE');
    expect(fixture.deleteUser).not.toHaveBeenCalled();
  });
});
