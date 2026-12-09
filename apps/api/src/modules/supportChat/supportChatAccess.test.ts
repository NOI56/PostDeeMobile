import { describe, expect, it } from 'vitest';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createSupportChatAccess } from './supportChatAccess.js';

const member = { id: 'member', provider: 'mock' as const };
const store = (plan: SubscriptionPlan | Error) => ({
  getPlan: async () => { if (plan instanceof Error) throw plan; return plan; }
});

describe('support chat access', () => {
  it('lets paid plans write and keeps the free plan to email', async () => {
    for (const plan of ['STARTER', 'PRO', 'BUSINESS'] as const) {
      expect(await createSupportChatAccess(store(plan))(member)).toBe(true);
    }
    expect(await createSupportChatAccess(store('BASIC'))(member)).toBe(false);
  });

  it('never locks a member out when the plan cannot be read', async () => {
    expect(await createSupportChatAccess(store(new Error('database down')))(member)).toBe(true);
    expect(await createSupportChatAccess(undefined)(member)).toBe(true);
  });

  it('ignores a plan claimed by a mock client and reads only the stored plan', async () => {
    const seen: unknown[] = [];
    const access = createSupportChatAccess({ getPlan: async user => { seen.push(user); return 'BASIC'; } });
    expect(await access({ ...member, subscriptionPlan: 'PRO' })).toBe(false);
    expect(seen).toEqual([{ id: 'member', provider: 'mock' }]);
  });
});
