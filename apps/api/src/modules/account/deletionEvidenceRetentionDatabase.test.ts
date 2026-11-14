import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it, vi } from 'vitest';
import { createPrismaAdminAccountDeletionStore } from '../admin/prismaAdminAccountDeletionStore.js';
import { createPrismaAdminDataSource } from '../admin/adminDataSource.js';
import type { AdminConsoleConfig } from '../admin/adminConfig.js';
import {
  createPrismaUploadSessionRepository,
  type PrismaUploadSessionClient
} from '../uploads/prismaUploadSessionRepository.js';
import { UploadSessionConflictError, type UploadOwnerStatus } from '../uploads/uploadSessionStore.js';
import { createDeletionEvidenceSweeper, deletionEvidenceRetentionDays } from './deletionEvidenceRetention.js';

// Opt-in only; refuse external hosts, default Postgres ports and existing app databases.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.hostname !== '127.0.0.1' || url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin DB tests require the dedicated loopback fixture cluster on port 55439');
  }
}
describe.skipIf(!databaseUrl)('deletion evidence retention in PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const repository = createPrismaUploadSessionRepository({ prisma: prisma as unknown as PrismaUploadSessionClient });
  // Far older than any other fixture row, so parallel DB test files keep theirs.
  const cutoff = new Date('2001-01-01T00:00:00.000Z');
  const older = new Date(cutoff.getTime() - 1);
  const ownerIds: string[] = [];
  const requestIds: string[] = [];
  afterAll(async () => {
    await prisma.managedOwnerOperation.deleteMany({ where: { ownerId: { in: ownerIds } } });
    await prisma.managedOwnerDeletionRun.deleteMany({ where: { ownerId: { in: ownerIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: ownerIds } } });
    await prisma.adminAccountDeletion.deleteMany({ where: { requestId: { in: requestIds } } });
    await prisma.$disconnect();
  });

  const owner = async (status: UploadOwnerStatus, updatedAt: Date, work: 'operation' | 'deletion-run' | 'none' = 'none') => {
    const ownerId = `retention-fixture-${randomUUID()}`;
    ownerIds.push(ownerId);
    // An explicit @updatedAt value is kept on create; work rows live in other tables.
    await prisma.managedUploadOwner.create({ data: { ownerId, status, deletionAuthorizedAt: cutoff, updatedAt } });
    if (work === 'operation') await prisma.managedOwnerOperation.create({ data: { id: randomUUID(), ownerId } });
    if (work === 'deletion-run') await prisma.managedOwnerDeletionRun.create({ data: { ownerId, runId: randomUUID() } });
    expect((await prisma.managedUploadOwner.findUniqueOrThrow({ where: { ownerId } })).updatedAt).toEqual(updatedAt);
    return ownerId;
  };
  const exists = async (ownerId: string) => (await prisma.managedUploadOwner.findUnique({ where: { ownerId } })) !== null;
  const ageOf = async (ownerId: string) => (await prisma.managedUploadOwner.findUniqueOrThrow({ where: { ownerId } })).updatedAt.getTime();

  it('prunes only finished deletion markers strictly older than the cutoff that hold no work, in bounded batches', async () => {
    const pruned = [await owner('DELETED', older), await owner('DELETED', new Date(cutoff.getTime() - 86_400_000))];
    const kept = [
      await owner('DELETED', cutoff),
      await owner('DELETING', older),
      await owner('ACTIVE', older),
      await owner('DELETED', older, 'operation'),
      await owner('DELETED', older, 'deletion-run')
    ];

    await expect(repository.pruneDeletedOwners({ deletedBefore: cutoff.toISOString(), limit: 1 })).resolves.toBe(1);
    await expect(repository.pruneDeletedOwners({ deletedBefore: cutoff.toISOString(), limit: 1 })).resolves.toBe(1);
    await expect(repository.pruneDeletedOwners({ deletedBefore: cutoff.toISOString(), limit: 1 })).resolves.toBe(0);

    for (const ownerId of pruned) expect(await exists(ownerId)).toBe(false);
    for (const ownerId of kept) expect(await exists(ownerId)).toBe(true);
  });

  it('does not refresh a deleted marker when later requests for that account are refused', async () => {
    const ownerId = await owner('DELETED', older);

    await repository.assertOwnerActive(ownerId).catch(() => undefined);
    await expect(repository.createForActiveOwner({ id: randomUUID(), ownerId, storageUploadId: randomUUID(),
      videoS3Key: `uploads/${randomUUID()}/video.mp4`, fileName: 'video.mp4', contentType: 'video/mp4', sizeBytes: 1,
      partSizeBytes: 1, partCount: 1, expiresAt: new Date(Date.now() + 60_000).toISOString() }))
      .rejects.toBeInstanceOf(UploadSessionConflictError);
    await expect(repository.runWithOwnerLifetime(ownerId, async () => 'admitted')).rejects.toBeInstanceOf(UploadSessionConflictError);
    await expect(repository.beginOwnerDeletion(ownerId)).resolves.toBe('DELETED');

    expect(await ageOf(ownerId)).toBe(older.getTime());

    // Only a repeated deletion run rewrites the marker (its row lock), which
    // needs a still-valid sign-in or operator retry right after the deletion.
    const release = await repository.acquireOwnerDeletion(ownerId);
    await release();
    expect(await ageOf(ownerId)).toBeGreaterThan(older.getTime());
  });

  it('prunes completed operator records strictly older than the cutoff and keeps pending ones', async () => {
    let clock = cutoff;
    const store = createPrismaAdminAccountDeletionStore(prisma, () => clock);
    const record = async (completedAt?: Date) => {
      const requestId = randomUUID();
      requestIds.push(requestId);
      clock = new Date('2000-01-01T00:00:00.000Z');
      await store.start({ requestId, actorId: 'fixture-owner', userId: `deleted-fixture-${requestId}`, reason: 'ทดสอบระยะเก็บ', intentHash: 'fixture' });
      if (completedAt) { clock = completedAt; await store.complete(requestId); }
      return requestId;
    };
    const prunedRecord = await record(older);
    const atCutoff = await record(cutoff);
    const pending = await record();
    const prunedUserId = (await store.find(prunedRecord))!.userId;

    await expect(store.pruneCompleted({ completedBefore: cutoff.toISOString(), limit: 500 })).resolves.toBe(1);

    expect(await store.find(prunedRecord)).toBeNull();
    expect(await store.find(atCutoff)).toMatchObject({ status: 'COMPLETED' });
    expect(await store.find(pending)).toMatchObject({ status: 'PENDING' });
    const config: AdminConsoleConfig = { origin: 'http://127.0.0.1:4174', environment: 'LOCAL', ownerUids: ['fixture-owner'], viewerUids: [],
      firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
    const history = await createPrismaAdminDataSource(prisma, config, () => cutoff).view('deletions', { query: prunedUserId });
    expect(history.rows).toEqual([]);
  });

  it('sweeps both tables through the real stores in batches', async () => {
    const log = vi.spyOn(console, 'log').mockImplementation(() => undefined);
    try {
      const markers = [await owner('DELETED', older), await owner('DELETED', older), await owner('DELETED', older)];
      const store = createPrismaAdminAccountDeletionStore(prisma, () => older);
      const requestId = randomUUID();
      requestIds.push(requestId);
      await store.start({ requestId, actorId: 'fixture-owner', userId: `deleted-fixture-${requestId}`, reason: 'ทดสอบระยะเก็บ', intentHash: 'fixture' });
      await store.complete(requestId);
      const sweeper = createDeletionEvidenceSweeper({
        pruneDeletedOwners: repository.pruneDeletedOwners,
        pruneCompletedAdminDeletions: store.pruneCompleted,
        now: () => new Date(cutoff.getTime() + deletionEvidenceRetentionDays * 86_400_000),
        batchSize: 2
      });

      await sweeper.runOnce();

      for (const ownerId of markers) expect(await exists(ownerId)).toBe(false);
      expect(await store.find(requestId)).toBeNull();
      expect(log).toHaveBeenCalledWith('Deletion evidence pruned', { owners: 3, adminRecords: 1 });
    } finally {
      log.mockRestore();
    }
  });
});
