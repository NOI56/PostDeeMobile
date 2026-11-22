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
  // Housekeeping: deletes processed deliveries received before `receivedBefore`
  // (PostProxy stops retrying a delivery after about 2.6 hours). Returns how
  // many were deleted.
  purgeProcessed: (input: { receivedBefore: Date }) => Promise<number>;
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
    },
    purgeProcessed: async ({ receivedBefore }) => {
      let deleted = 0;
      for (const [deliveryId, event] of events) {
        if (event.processedAt && event.receivedAt < receivedBefore) {
          events.delete(deliveryId);
          deleted += 1;
        }
      }
      return deleted;
    }
  };
};
