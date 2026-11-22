import { describe, expect, it, vi } from 'vitest';

import { createCaptionStyleMemoryStoreFromConfig } from './captionStyleMemoryStoreFactory.js';
import type { PrismaCaptionStyleMemoryClient } from './prismaCaptionStyleMemoryRepository.js';

describe('createCaptionStyleMemoryStoreFromConfig', () => {
  it('uses the in-memory store when TEMPLATE_STORE is memory', async () => {
    const store = createCaptionStyleMemoryStoreFromConfig({ config: { templateStore: 'memory' } });

    const memory = await store.setRememberEdits({ userId: 'local-dev-user', rememberEdits: false });

    expect(await store.read('local-dev-user')).toEqual(memory);
    expect(store.deleteAllForUser).toEqual(expect.any(Function));
  });

  it('uses the Prisma repository when TEMPLATE_STORE is prisma', async () => {
    const updatedAt = new Date('2026-11-22T01:00:00.000Z');
    const prisma = {
      captionStyleMemory: {
        findUnique: vi.fn(async () => ({
          userId: 'user-1', rememberEdits: false, slots: [], createdAt: updatedAt, updatedAt
        })),
        create: vi.fn(),
        updateMany: vi.fn()
      }
    };
    const store = createCaptionStyleMemoryStoreFromConfig({
      config: { templateStore: 'prisma' },
      prisma: prisma as unknown as PrismaCaptionStyleMemoryClient
    });

    expect(await store.read('user-1')).toEqual({
      rememberEdits: false, slots: [], updatedAt: '2026-11-22T01:00:00.000Z'
    });
    expect(prisma.captionStyleMemory.findUnique).toHaveBeenCalledWith({ where: { userId: 'user-1' } });
  });

  it('requires a Prisma client when Prisma storage is configured', () => {
    expect(() => createCaptionStyleMemoryStoreFromConfig({ config: { templateStore: 'prisma' } }))
      .toThrow('Prisma caption style memory store requires a Prisma client');
  });
});
