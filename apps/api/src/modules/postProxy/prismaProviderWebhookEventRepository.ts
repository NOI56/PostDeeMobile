import {
  createInMemoryProviderWebhookEventStore,
  type ProviderWebhookEventStore,
  type ProviderWebhookProvider
} from './providerWebhookEventStore.js';

type ProviderWebhookEventDelegate = {
  createMany: (args: {
    data: Array<{ deliveryId: string; provider: ProviderWebhookProvider; type: string; receivedAt: Date }>;
    skipDuplicates: true;
  }) => Promise<{ count: number }>;
  findUnique: (args: {
    where: { deliveryId: string };
    select: { processedAt: true };
  }) => Promise<{ processedAt: Date | null } | null>;
  updateMany: (args: {
    where: { deliveryId: string; processedAt: null };
    data: { processedAt: Date };
  }) => Promise<{ count: number }>;
  deleteMany: (args: {
    where: { receivedAt: { lt: Date }; processedAt: { not: null } };
  }) => Promise<{ count: number }>;
};

export type PrismaProviderWebhookEventClient = {
  providerWebhookEvent: ProviderWebhookEventDelegate;
};

export const createPrismaProviderWebhookEventRepository = ({
  prisma
}: {
  prisma: PrismaProviderWebhookEventClient;
}): ProviderWebhookEventStore => ({
  begin: async ({ provider, deliveryId, type, receivedAt }) => {
    // INSERT ... ON CONFLICT DO NOTHING, so concurrent deliveries of the same
    // id never fail on the primary key.
    const created = await prisma.providerWebhookEvent.createMany({
      data: [{ deliveryId, provider, type, receivedAt }],
      skipDuplicates: true
    });
    if (created.count === 1) return 'new';
    const existing = await prisma.providerWebhookEvent.findUnique({
      where: { deliveryId },
      select: { processedAt: true }
    });
    return existing?.processedAt ? 'processed' : 'retry';
  },
  markProcessed: async ({ deliveryId, processedAt }) => {
    // Conditional, so the first processing time is kept.
    await prisma.providerWebhookEvent.updateMany({
      where: { deliveryId, processedAt: null },
      data: { processedAt }
    });
  },
  // Uses the receivedAt index; unprocessed rows stay for a later retry.
  purgeProcessed: async ({ receivedBefore }) => (await prisma.providerWebhookEvent.deleteMany({
    where: { receivedAt: { lt: receivedBefore }, processedAt: { not: null } }
  })).count
});

export const createProviderWebhookEventStore = ({
  prisma
}: {
  prisma?: PrismaProviderWebhookEventClient;
} = {}): ProviderWebhookEventStore =>
  prisma
    ? createPrismaProviderWebhookEventRepository({ prisma })
    : createInMemoryProviderWebhookEventStore();
