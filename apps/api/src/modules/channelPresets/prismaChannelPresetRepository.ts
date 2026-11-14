import {
  channelPresetListQueryCap,
  type ChannelPreset,
  type ChannelPresetChannel,
  type ChannelPresetStore
} from './channelPresetStore.js';
import { readStoredChannelPresetChannels } from './channelPresetValidation.js';

type PrismaChannelPreset = {
  id: string;
  name: string;
  // Json column; re-validated on every read.
  channels: unknown;
  createdAt: Date;
  updatedAt: Date;
};

type ChannelPresetDelegate = {
  findMany: (args: {
    where: { userId: string };
    orderBy: [{ createdAt: 'asc' }, { id: 'asc' }];
    take: number;
  }) => Promise<PrismaChannelPreset[]>;
  findFirst: (args: { where: { id: string; userId: string } }) => Promise<PrismaChannelPreset | null>;
  count: (args: { where: { userId: string } }) => Promise<number>;
  create: (args: {
    data: { userId: string; name: string; channels: ChannelPresetChannel[] };
  }) => Promise<PrismaChannelPreset>;
  updateMany: (args: {
    where: { id: string; userId: string };
    data: { name: string; channels: ChannelPresetChannel[] };
  }) => Promise<{ count: number }>;
  deleteMany: (args: { where: { id: string; userId: string } }) => Promise<{ count: number }>;
};

export type PrismaChannelPresetClient = {
  channelPreset: ChannelPresetDelegate;
};

const mapChannelPreset = (preset: PrismaChannelPreset): ChannelPreset => ({
  id: preset.id,
  name: preset.name,
  channels: readStoredChannelPresetChannels(preset.channels),
  createdAt: preset.createdAt.toISOString(),
  updatedAt: preset.updatedAt.toISOString()
});

// No deleteAllForUser: deleting the User row cascades to every preset.
export const createPrismaChannelPresetRepository = ({
  prisma
}: {
  prisma: PrismaChannelPresetClient;
}): ChannelPresetStore => ({
  list: async ({ userId }) => {
    const presets = await prisma.channelPreset.findMany({
      where: { userId },
      orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
      take: channelPresetListQueryCap
    });

    return presets.map(mapChannelPreset);
  },
  count: ({ userId }) => prisma.channelPreset.count({ where: { userId } }),
  create: async ({ userId, name, channels }) => {
    const preset = await prisma.channelPreset.create({
      data: { userId, name, channels }
    });

    return mapChannelPreset(preset);
  },
  update: async ({ userId, presetId, name, channels }) => {
    // updateMany keeps the owner in the WHERE clause; @updatedAt is set by Prisma.
    const result = await prisma.channelPreset.updateMany({
      where: { id: presetId, userId },
      data: { name, channels }
    });

    if (result.count === 0) {
      return undefined;
    }

    const preset = await prisma.channelPreset.findFirst({
      where: { id: presetId, userId }
    });

    return preset ? mapChannelPreset(preset) : undefined;
  },
  remove: async ({ userId, presetId }) => {
    const result = await prisma.channelPreset.deleteMany({
      where: { id: presetId, userId }
    });

    return result.count > 0;
  }
});
