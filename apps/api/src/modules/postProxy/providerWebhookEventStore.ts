export type ProviderWebhookProvider = 'POSTPROXY';

/**
 * - `new`: first time this delivery id is seen; it was recorded.
 * - `retry`: seen before but never marked processed (an earlier attempt
 *   failed), so it should be dispatched again.
 * - `processed`: already handled; acknowledge without dispatching.
 */
export type ProviderWebhookEventState = 'new' | 'retry' | 'processed';

export type ProviderWebhookEventStore = {
  begin: (input: {
    provider: ProviderWebhookProvider;
    deliveryId: string;
    type: string;
    receivedAt: Date;
  }) => Promise<ProviderWebhookEventState>;
  markProcessed: (input: { deliveryId: string; processedAt: Date }) => Promise<void>;
};

export const createInMemoryProviderWebhookEventStore = (): ProviderWebhookEventStore => {
  const events = new Map<string, {
    provider: ProviderWebhookProvider;
    type: string;
    receivedAt: Date;
    processedAt?: Date;
  }>();

  return {
    begin: async ({ provider, deliveryId, type, receivedAt }) => {
      const existing = events.get(deliveryId);
      if (!existing) {
        events.set(deliveryId, { provider, type, receivedAt });
        return 'new';
      }
      return existing.processedAt ? 'processed' : 'retry';
    },
    markProcessed: async ({ deliveryId, processedAt }) => {
      const existing = events.get(deliveryId);
      if (existing && !existing.processedAt) {
        existing.processedAt = processedAt;
      }
    }
  };
};
