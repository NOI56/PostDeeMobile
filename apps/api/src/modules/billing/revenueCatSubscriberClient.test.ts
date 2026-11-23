import { describe, expect, it, vi } from 'vitest';

import {
  RevenueCatSubscriberProviderError,
  RevenueCatSubscriberUnavailableError,
  createRevenueCatSubscriberClient
} from './revenueCatSubscriberClient.js';

describe('createRevenueCatSubscriberClient', () => {
  it('requires a server-side RevenueCat REST API key', async () => {
    const client = createRevenueCatSubscriberClient({
      now: () => new Date('2026-07-15T00:00:00.000Z')
    });

    await expect(client.loadSubscriber('seller-1')).rejects.toBeInstanceOf(
      RevenueCatSubscriberUnavailableError
    );
  });

  it('loads only active entitlements while honoring lifetime and grace access', async () => {
    const fetchImpl = vi.fn().mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({
        request_date_ms: Date.parse('2026-07-15T00:00:00.000Z'),
        subscriber: {
          entitlements: {
            pro: {
              product_identifier: 'postdee_pro_monthly',
              expires_date: '2026-08-15T00:00:00.000Z'
            },
            expired: {
              product_identifier: 'expired_product',
              expires_date: '2026-06-15T00:00:00.000Z'
            },
            lifetime: {
              product_identifier: 'lifetime_product',
              expires_date: null
            },
            starter: {
              product_identifier: 'postdee_starter_monthly',
              expires_date: '2026-07-14T00:00:00.000Z'
            }
          },
          subscriptions: {
            postdee_pro_monthly: { is_sandbox: false, store: 'play_store' },
            lifetime_product: { is_sandbox: true, store: 'test_store' },
            postdee_starter_monthly: {
              is_sandbox: false, store: 'app_store',
              grace_period_expires_date: '2026-07-20T00:00:00.000Z'
            }
          }
        }
      })
    });
    const client = createRevenueCatSubscriberClient({
      apiKey: 'rc-secret-key',
      baseUrl: 'https://api.revenuecat.test/v1/',
      fetchImpl,
      now: () => new Date('2026-07-15T00:00:00.000Z')
    });

    await expect(client.loadSubscriber('seller/one')).resolves.toEqual({
      observedAtMs: Date.parse('2026-07-15T00:00:00.000Z'),
      activeEntitlements: [
        {
          id: 'pro',
          productId: 'postdee_pro_monthly',
          isSandbox: false, store: 'PLAY_STORE',
          expiresAt: '2026-08-15T00:00:00.000Z'
        },
        {
          id: 'lifetime',
          productId: 'lifetime_product',
          isSandbox: true, store: 'TEST_STORE'
        },
        {
          id: 'starter',
          productId: 'postdee_starter_monthly',
          isSandbox: false, store: 'APP_STORE',
          expiresAt: '2026-07-20T00:00:00.000Z'
        }
      ],
      subscriptions: [
        { productId: 'postdee_pro_monthly', willRenew: true, billingIssue: false, refunded: false,
          isSandbox: false, store: 'PLAY_STORE' },
        { productId: 'lifetime_product', willRenew: true, billingIssue: false, refunded: false,
          isSandbox: true, store: 'TEST_STORE' },
        { productId: 'postdee_starter_monthly', expiresAt: '2026-07-20T00:00:00.000Z', willRenew: true,
          billingIssue: false, refunded: false, isSandbox: false, store: 'APP_STORE' }
      ]
    });
    expect(fetchImpl).toHaveBeenCalledWith(
      'https://api.revenuecat.test/v1/subscribers/seller%2Fone',
      {
        method: 'GET',
        headers: { Authorization: 'Bearer rc-secret-key' },
        signal: expect.any(AbortSignal)
      }
    );
  });

  it('uses the local observation time only when RevenueCat omits request_date_ms', async () => {
    const client = createRevenueCatSubscriberClient({
      apiKey: 'rc-secret-key',
      now: () => new Date('2026-07-15T00:00:00.123Z'),
      fetchImpl: vi.fn().mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => ({
          subscriber: {
            entitlements: {},
            subscriptions: {}
          }
        })
      })
    });

    await expect(client.loadSubscriber('seller-1')).resolves.toEqual({
      observedAtMs: Date.parse('2026-07-15T00:00:00.123Z'),
      activeEntitlements: [],
      subscriptions: []
    });
  });

  it.each([0, -1, 1.5, Number.MAX_SAFE_INTEGER + 1])(
    'fails closed for invalid RevenueCat request_date_ms %s',
    async (requestDateMs) => {
      const client = createRevenueCatSubscriberClient({
        apiKey: 'rc-secret-key',
        fetchImpl: vi.fn().mockResolvedValue({
          ok: true,
          status: 200,
          json: async () => ({
            request_date_ms: requestDateMs,
            subscriber: {
              entitlements: {},
              subscriptions: {}
            }
          })
        })
      });

      await expect(client.loadSubscriber('seller-1')).rejects.toBeInstanceOf(
        RevenueCatSubscriberProviderError
      );
    }
  );

  it('fails closed when RevenueCat returns malformed customer data', async () => {
    const client = createRevenueCatSubscriberClient({
      apiKey: 'rc-secret-key',
      fetchImpl: vi.fn().mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => ({ subscriber: { entitlements: [] } })
      })
    });

    await expect(client.loadSubscriber('seller-1')).rejects.toBeInstanceOf(
      RevenueCatSubscriberProviderError
    );
  });

  it('does not expose RevenueCat upstream failures', async () => {
    const client = createRevenueCatSubscriberClient({
      apiKey: 'rc-secret-key',
      fetchImpl: vi.fn().mockResolvedValue({
        ok: false,
        status: 401,
        json: async () => ({ message: 'secret upstream detail' })
      })
    });

    await expect(client.loadSubscriber('seller-1')).rejects.toMatchObject({
      name: 'RevenueCatSubscriberProviderError',
      message: 'RevenueCat subscriber lookup failed'
    });
  });

  it('lists every subscription with renewal, billing issue and refund state for extra account sets', async () => {
    const client = createRevenueCatSubscriberClient({
      apiKey: 'rc-secret-key',
      fetchImpl: vi.fn().mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => ({
          request_date_ms: Date.parse('2026-11-24T00:00:00.000Z'),
          subscriber: {
            entitlements: {},
            subscriptions: {
              postdee_extra_sets_2_monthly: {
                is_sandbox: true, store: 'test_store', expires_date: '2026-12-20T00:00:00.000Z',
                grace_period_expires_date: '2026-12-27T00:00:00.000Z',
                unsubscribe_detected_at: '2026-11-23T00:00:00.000Z',
                billing_issues_detected_at: '2026-11-22T00:00:00.000Z'
              },
              postdee_extra_sets_1_monthly: {
                is_sandbox: true, store: 'test_store', expires_date: '2026-11-01T00:00:00.000Z',
                refunded_at: '2026-10-20T00:00:00.000Z'
              },
              postdee_extra_sets_3_monthly: { is_sandbox: true, store: 'test_store', expires_date: 'not a date' }
            }
          }
        })
      })
    });

    const snapshot = await client.loadSubscriber('seller-1');
    expect(snapshot.activeEntitlements).toEqual([]);
    expect(snapshot.subscriptions).toEqual([
      { productId: 'postdee_extra_sets_2_monthly', expiresAt: '2026-12-27T00:00:00.000Z', willRenew: false,
        billingIssue: true, refunded: false, isSandbox: true, store: 'TEST_STORE' },
      { productId: 'postdee_extra_sets_1_monthly', expiresAt: '2026-11-01T00:00:00.000Z', willRenew: false,
        billingIssue: false, refunded: true, isSandbox: true, store: 'TEST_STORE' },
      { productId: 'postdee_extra_sets_3_monthly', willRenew: true, billingIssue: false, refunded: false,
        isSandbox: true, store: 'TEST_STORE', unreadable: true }
    ]);
  });
});
