import { describe, expect, it, vi } from 'vitest';

import { createChannelPresetStoreFromConfig } from './channelPresetStoreFactory.js';
import type { PrismaChannelPresetClient } from './prismaChannelPresetRepository.js';

const tiktok = {
  platform: 'TIKTOK' as const,
  connectionId: null,
  settings: { mode: 'inboxDraft' as const }
};

describe('createChannelPresetStoreFromConfig', () => {
  it('uses the in-memory store when TEMPLATE_STORE is memory', async () => {
    const store = createChannelPresetStoreFromConfig({ config: { templateStore: 'memory' } });

    const preset = await store.create({ userId: 'local-dev-user', name: 'Memory', channels: [tiktok] });

    expect(await store.list({ userId: 'local-dev-user' })).toEqual([preset]);
    expect(store.deleteAllForUser).toEqual(expect.any(Function));
  });

  it('uses the Prisma repository when TEMPLATE_STORE is prisma', async () => {
    const createdAt = new Date('2026-11-14T03:00:00.000Z');
    const prisma = {
      channelPreset: {
        findMany: vi.fn(async () => [
          { id: 'preset-1', name: 'Prisma', channels: [tiktok], createdAt, updatedAt: createdAt }
        ]),
        findFirst: vi.fn(),
        count: vi.fn(),
        create: vi.fn(),
        updateMany: vi.fn(),
        deleteMany: vi.fn()
      }
    };
    const store = createChannelPresetStoreFromConfig({
      config: { templateStore: 'prisma' },
      prisma: prisma as unknown as PrismaChannelPresetClient
    });

    expect(await store.list({ userId: 'user-1' })).toEqual([
      {
        id: 'preset-1',
        name: 'Prisma',
        channels: [tiktok],
        createdAt: '2026-11-14T03:00:00.000Z',
        updatedAt: '2026-11-14T03:00:00.000Z'
      }
    ]);
    expect(prisma.channelPreset.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: { userId: 'user-1' }
    }));
  });

  it('requires a Prisma client when Prisma storage is configured', () => {
    expect(() => createChannelPresetStoreFromConfig({ config: { templateStore: 'prisma' } }))
      .toThrow('Prisma channel preset store requires a Prisma client');
  });
});
