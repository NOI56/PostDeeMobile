import { describe, expect, it, vi } from 'vitest';

import type { ChannelPresetChannel } from './channelPresetStore.js';
import {
  createPrismaChannelPresetRepository,
  type PrismaChannelPresetClient
} from './prismaChannelPresetRepository.js';

const tiktok: ChannelPresetChannel = {
  platform: 'TIKTOK',
  connectionId: 'conn-tiktok-1',
  settings: { mode: 'inboxDraft' }
};
const youtube: ChannelPresetChannel = {
  platform: 'YOUTUBE_SHORTS',
  connectionId: null,
  settings: { visibility: 'public', madeForKids: null }
};

const createdAt = new Date('2026-11-14T03:00:00.000Z');
const updatedAt = new Date('2026-11-14T03:05:00.000Z');

const row = (overrides: Record<string, unknown> = {}) => ({
  id: 'preset-1',
  name: 'Morning',
  channels: [tiktok, youtube],
  createdAt,
  updatedAt,
  ...overrides
});

const createPrisma = () => ({
  channelPreset: {
    findMany: vi.fn(async () => [row()]),
    findFirst: vi.fn(async () => row()),
    count: vi.fn(async () => 3),
    create: vi.fn(async () => row()),
    updateMany: vi.fn(async () => ({ count: 1 })),
    deleteMany: vi.fn(async () => ({ count: 1 }))
  }
});

const createRepository = (prisma: ReturnType<typeof createPrisma>) =>
  createPrismaChannelPresetRepository({ prisma: prisma as unknown as PrismaChannelPresetClient });

describe('createPrismaChannelPresetRepository', () => {
  it('lists the owner presets oldest first with a bounded query', async () => {
    const prisma = createPrisma();
    const repository = createRepository(prisma);

    const presets = await repository.list({ userId: 'user-1' });

    expect(prisma.channelPreset.findMany).toHaveBeenCalledWith({
      where: { userId: 'user-1' },
      orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
      take: 20
    });
    expect(presets).toEqual([
      {
        id: 'preset-1',
        name: 'Morning',
        channels: [tiktok, youtube],
        createdAt: '2026-11-14T03:00:00.000Z',
        updatedAt: '2026-11-14T03:05:00.000Z'
      }
    ]);
  });

  it('drops malformed stored channels instead of failing the list', async () => {
    const prisma = createPrisma();
    prisma.channelPreset.findMany.mockResolvedValue([
      row({
        channels: [
          tiktok,
          { platform: 'SHOPEE_VIDEO', connectionId: null, settings: {} },
          { ...tiktok, settings: { mode: 'directPost', privacyLevel: 'SELF_ONLY' } },
          { ...tiktok, connectionId: 'conn-tiktok-2' },
          youtube
        ]
      }),
      row({ id: 'preset-2', channels: { TIKTOK: tiktok } }),
      row({ id: 'preset-3', channels: null })
    ]);
    const repository = createRepository(prisma);

    const presets = await repository.list({ userId: 'user-1' });

    expect(presets.map((preset) => [preset.id, preset.channels])).toEqual([
      ['preset-1', [tiktok, youtube]],
      ['preset-2', []],
      ['preset-3', []]
    ]);
  });

  it('echoes a stored YouTube AI answer only on rows that have one', async () => {
    const prisma = createPrisma();
    const youtubeWithAnswer: ChannelPresetChannel = {
      ...youtube,
      settings: { visibility: 'unlisted', madeForKids: false, containsSyntheticMedia: false }
    };
    prisma.channelPreset.findMany.mockResolvedValue([
      row({ channels: [youtubeWithAnswer] }),
      row({ id: 'preset-2', channels: [youtube] })
    ]);
    const repository = createRepository(prisma);

    const [withAnswer, older] = await repository.list({ userId: 'user-1' });

    expect(withAnswer.channels).toEqual([youtubeWithAnswer]);
    expect(older.channels).toEqual([youtube]);
    expect(Object.keys(older.channels[0].settings)).toEqual(['visibility', 'madeForKids']);
  });

  it('echoes stored Instagram and Facebook AI labels only on rows that have one', async () => {
    const prisma = createPrisma();
    const instagram: ChannelPresetChannel = {
      platform: 'INSTAGRAM_REELS',
      connectionId: 'conn-ig-1',
      settings: { shareToFeed: true }
    };
    const facebook: ChannelPresetChannel = {
      platform: 'FACEBOOK_REELS',
      connectionId: null,
      settings: { mode: 'pageDraft' }
    };
    const instagramWithLabel: ChannelPresetChannel = {
      ...instagram,
      settings: { shareToFeed: false, isAiGenerated: true }
    };
    const facebookWithLabel: ChannelPresetChannel = {
      ...facebook,
      settings: { mode: null, isAiGenerated: null }
    };
    prisma.channelPreset.findMany.mockResolvedValue([
      row({ channels: [instagramWithLabel, facebookWithLabel] }),
      row({ id: 'preset-2', channels: [instagram, facebook] }),
      row({
        id: 'preset-3',
        channels: [
          { ...instagram, settings: { shareToFeed: true, isAiGenerated: 'yes' } },
          { ...facebook, settings: { mode: 'publish', isAiGenerated: false, publishMode: 'PUBLISH' } },
          tiktok
        ]
      })
    ]);
    const repository = createRepository(prisma);

    const [withLabels, older, invalid] = await repository.list({ userId: 'user-1' });

    expect(withLabels.channels).toEqual([instagramWithLabel, facebookWithLabel]);
    expect(Object.keys(withLabels.channels[0].settings)).toEqual(['shareToFeed', 'isAiGenerated']);
    expect(Object.keys(withLabels.channels[1].settings)).toEqual(['mode', 'isAiGenerated']);
    expect(older.channels).toEqual([instagram, facebook]);
    expect(Object.keys(older.channels[0].settings)).toEqual(['shareToFeed']);
    expect(Object.keys(older.channels[1].settings)).toEqual(['mode']);
    expect(invalid.channels).toEqual([tiktok]);
  });

  it('counts presets by owner', async () => {
    const prisma = createPrisma();
    const repository = createRepository(prisma);

    await expect(repository.count({ userId: 'user-1' })).resolves.toBe(3);
    expect(prisma.channelPreset.count).toHaveBeenCalledWith({ where: { userId: 'user-1' } });
  });

  it('creates a preset for the owner', async () => {
    const prisma = createPrisma();
    const repository = createRepository(prisma);

    const preset = await repository.create({ userId: 'user-1', name: 'Morning', channels: [tiktok, youtube] });

    expect(prisma.channelPreset.create).toHaveBeenCalledWith({
      data: { userId: 'user-1', name: 'Morning', channels: [tiktok, youtube] }
    });
    expect(preset).toEqual({
      id: 'preset-1',
      name: 'Morning',
      channels: [tiktok, youtube],
      createdAt: '2026-11-14T03:00:00.000Z',
      updatedAt: '2026-11-14T03:05:00.000Z'
    });
  });

  it('updates only a preset the owner holds and returns the stored row', async () => {
    const prisma = createPrisma();
    prisma.channelPreset.findFirst.mockResolvedValue(row({ name: 'Evening', channels: [youtube] }));
    const repository = createRepository(prisma);

    const preset = await repository.update({
      userId: 'user-1',
      presetId: 'preset-1',
      name: 'Evening',
      channels: [youtube]
    });

    expect(prisma.channelPreset.updateMany).toHaveBeenCalledWith({
      where: { id: 'preset-1', userId: 'user-1' },
      data: { name: 'Evening', channels: [youtube] }
    });
    expect(prisma.channelPreset.findFirst).toHaveBeenCalledWith({
      where: { id: 'preset-1', userId: 'user-1' }
    });
    expect(preset).toMatchObject({ id: 'preset-1', name: 'Evening', channels: [youtube] });
  });

  it('returns nothing when the preset is missing or belongs to someone else', async () => {
    const prisma = createPrisma();
    prisma.channelPreset.updateMany.mockResolvedValue({ count: 0 });
    const repository = createRepository(prisma);

    await expect(repository.update({
      userId: 'user-2',
      presetId: 'preset-1',
      name: 'Taken',
      channels: [tiktok]
    })).resolves.toBeUndefined();
    expect(prisma.channelPreset.findFirst).not.toHaveBeenCalled();
  });

  it('returns nothing when the preset disappears between update and read', async () => {
    const prisma = createPrisma();
    prisma.channelPreset.findFirst.mockResolvedValue(null as never);
    const repository = createRepository(prisma);

    await expect(repository.update({
      userId: 'user-1',
      presetId: 'preset-1',
      name: 'Gone',
      channels: [tiktok]
    })).resolves.toBeUndefined();
  });

  it('deletes a preset only for its owner', async () => {
    const prisma = createPrisma();
    prisma.channelPreset.deleteMany
      .mockResolvedValueOnce({ count: 1 })
      .mockResolvedValueOnce({ count: 0 });
    const repository = createRepository(prisma);

    await expect(repository.remove({ userId: 'user-1', presetId: 'preset-1' })).resolves.toBe(true);
    await expect(repository.remove({ userId: 'user-2', presetId: 'preset-1' })).resolves.toBe(false);
    expect(prisma.channelPreset.deleteMany).toHaveBeenNthCalledWith(1, {
      where: { id: 'preset-1', userId: 'user-1' }
    });
    expect(prisma.channelPreset.deleteMany).toHaveBeenNthCalledWith(2, {
      where: { id: 'preset-1', userId: 'user-2' }
    });
  });

  it('relies on the User cascade for account deletion', () => {
    expect(createRepository(createPrisma()).deleteAllForUser).toBeUndefined();
  });
});
