import type { ServerConfig } from '../../config/env.js';
import { type CaptionStyleMemoryStore, createCaptionStyleMemoryStore } from './captionStyleMemoryStore.js';
import {
  type PrismaCaptionStyleMemoryClient,
  createPrismaCaptionStyleMemoryRepository
} from './prismaCaptionStyleMemoryRepository.js';

// Caption style memory is a small member-owned setting like channel presets,
// so it shares the TEMPLATE_STORE switch instead of adding a new variable.
type CaptionStyleMemoryStoreConfig = Pick<ServerConfig, 'templateStore'>;

export const createCaptionStyleMemoryStoreFromConfig = ({
  config,
  prisma,
  now
}: {
  config: CaptionStyleMemoryStoreConfig;
  prisma?: PrismaCaptionStyleMemoryClient;
  now?: () => Date;
}): CaptionStyleMemoryStore => {
  if (config.templateStore === 'prisma') {
    if (!prisma) {
      throw new Error('Prisma caption style memory store requires a Prisma client');
    }

    return createPrismaCaptionStyleMemoryRepository({ prisma, now });
  }

  return createCaptionStyleMemoryStore({ now });
};
