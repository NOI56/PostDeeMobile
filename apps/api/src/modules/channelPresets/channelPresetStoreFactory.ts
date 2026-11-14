import type { ServerConfig } from '../../config/env.js';
import { type ChannelPresetStore, createChannelPresetStore } from './channelPresetStore.js';
import {
  type PrismaChannelPresetClient,
  createPrismaChannelPresetRepository
} from './prismaChannelPresetRepository.js';

// Presets are small member-owned settings like caption templates, so they
// share the TEMPLATE_STORE switch instead of adding a new variable.
type ChannelPresetStoreConfig = Pick<ServerConfig, 'templateStore'>;

export const createChannelPresetStoreFromConfig = ({
  config,
  prisma,
  now
}: {
  config: ChannelPresetStoreConfig;
  prisma?: PrismaChannelPresetClient;
  now?: () => Date;
}): ChannelPresetStore => {
  if (config.templateStore === 'prisma') {
    if (!prisma) {
      throw new Error('Prisma channel preset store requires a Prisma client');
    }

    return createPrismaChannelPresetRepository({ prisma });
  }

  return createChannelPresetStore({ now });
};
