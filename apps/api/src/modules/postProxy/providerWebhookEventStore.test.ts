import { describe, expect, it, vi } from 'vitest';

import { createPrismaProviderWebhookEventRepository, createProviderWebhookEventStore } from './prismaProviderWebhookEventRepository.js';
import { createInMemoryProviderWebhookEventStore } from './providerWebhookEventStore.js';

const receivedAt = new Date('2026-11-22T08:00:00.000Z');
const processedAt = new Date('2026-11-22T08:00:01.000Z');
const event = { provider: 'POSTPROXY' as const, deliveryId: 'whevt_1', type: 'post.processed', receivedAt };

describe('provider webhook event stores', () => {
  it('memory store: records once, retries until processed, then reports processed', async () => {
    const store = createInMemoryProviderWebhookEventStore();
    await expect(store.begin(event)).resolves.toBe('new');
    await expect(store.begin(event)).resolves.toBe('retry');
    await store.markProcessed({ deliveryId: 'whevt_1', processedAt });
    await expect(store.begin(event)).resolves.toBe('processed');
    await expect(store.begin({ ...event, deliveryId: 'whevt_2' })).resolves.toBe('new');
  });

  it('Prisma repository: inserts without conflicts and reads the processed marker', async () => {
    const delegate = {
      createMany: vi.fn().mockResolvedValueOnce({ count: 1 }).mockResolvedValue({ count: 0 }),
      findUnique: vi.fn().mockResolvedValueOnce({ processedAt: null }).mockResolvedValueOnce({ processedAt }),
      updateMany: vi.fn().mockResolvedValue({ count: 1 }),
      deleteMany: vi.fn().mockResolvedValue({ count: 4 })
    };
    const store = createPrismaProviderWebhookEventRepository({ prisma: { providerWebhookEvent: delegate } });

    await expect(store.begin(event)).resolves.toBe('new');
    expect(delegate.createMany).toHaveBeenCalledWith({
      data: [{ deliveryId: 'whevt_1', provider: 'POSTPROXY', type: 'post.processed', receivedAt }],
      skipDuplicates: true
    });
    expect(delegate.findUnique).not.toHaveBeenCalled();
    await expect(store.begin(event)).resolves.toBe('retry');
    await expect(store.begin(event)).resolves.toBe('processed');
    expect(delegate.findUnique).toHaveBeenCalledWith({ where: { deliveryId: 'whevt_1' }, select: { processedAt: true } });

    await store.markProcessed({ deliveryId: 'whevt_1', processedAt });
    expect(delegate.updateMany).toHaveBeenCalledWith({
      where: { deliveryId: 'whevt_1', processedAt: null },
      data: { processedAt }
    });

    const cutoff = new Date('2026-10-23T08:00:00.000Z');
    await expect(store.purgeProcessed({ receivedBefore: cutoff })).resolves.toBe(4);
    expect(delegate.deleteMany).toHaveBeenCalledWith({
      where: { receivedAt: { lt: cutoff }, processedAt: { not: null } }
    });
  });

  it('memory store: purges only processed deliveries received before the cutoff', async () => {
    const store = createInMemoryProviderWebhookEventStore();
    await store.begin(event);
    await store.markProcessed({ deliveryId: 'whevt_1', processedAt });
    await store.begin({ ...event, deliveryId: 'whevt_unprocessed' });
    await store.begin({ ...event, deliveryId: 'whevt_recent', receivedAt: new Date('2026-11-23T08:00:00.000Z') });
    await store.markProcessed({ deliveryId: 'whevt_recent', processedAt: new Date('2026-11-23T08:00:01.000Z') });

    await expect(store.purgeProcessed({ receivedBefore: new Date('2026-11-23T00:00:00.000Z') })).resolves.toBe(1);
    await expect(store.begin(event)).resolves.toBe('new');
    await expect(store.begin({ ...event, deliveryId: 'whevt_unprocessed' })).resolves.toBe('retry');
    await expect(store.begin({ ...event, deliveryId: 'whevt_recent' })).resolves.toBe('processed');
  });

  it('factory picks Prisma when a client exists, memory otherwise', async () => {
    const delegate = {
      createMany: vi.fn().mockResolvedValue({ count: 1 }),
      findUnique: vi.fn(),
      updateMany: vi.fn(),
      deleteMany: vi.fn()
    };
    await createProviderWebhookEventStore({ prisma: { providerWebhookEvent: delegate } }).begin(event);
    expect(delegate.createMany).toHaveBeenCalledOnce();
    await expect(createProviderWebhookEventStore().begin(event)).resolves.toBe('new');
  });
});
