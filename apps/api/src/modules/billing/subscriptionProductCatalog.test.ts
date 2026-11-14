import { describe, expect, it } from 'vitest';

import { readServerConfig } from '../../config/env.js';
import {
  readRevenueCatSubscriptionProduct,
  readSubscriptionProductBaseId,
  type RevenueCatSubscriptionProductConfig
} from './subscriptionProductCatalog.js';

const defaults = () => readServerConfig({});

describe('readSubscriptionProductBaseId', () => {
  it('drops a Google Play base plan suffix', () => {
    expect(readSubscriptionProductBaseId('postdee_pro_yearly:yearly')).toBe('postdee_pro_yearly');
    expect(readSubscriptionProductBaseId('  postdee_starter_monthly:p1m ')).toBe('postdee_starter_monthly');
  });

  it.each([
    ['postdee_pro_monthly', 'postdee_pro_monthly'],
    ['  postdee_pro_monthly  ', 'postdee_pro_monthly'],
    [':yearly', ':yearly'],
    ['postdee_pro_yearly:', 'postdee_pro_yearly:'],
    ['a:b:c', 'a:b:c'],
    ['', '']
  ])('keeps %j as %j when it is not a subscription:base-plan pair', (productId, expected) => {
    expect(readSubscriptionProductBaseId(productId)).toBe(expected);
  });
});

describe('readRevenueCatSubscriptionProduct', () => {
  it.each([
    ['postdee_starter_monthly', 'STARTER', 'MONTHLY'],
    ['postdee_pro_monthly', 'PRO', 'MONTHLY'],
    ['postdee_business_monthly', 'BUSINESS', 'MONTHLY'],
    ['postdee_starter_yearly', 'STARTER', 'YEARLY'],
    ['postdee_pro_yearly', 'PRO', 'YEARLY'],
    ['postdee_business_yearly', 'BUSINESS', 'YEARLY'],
    ['postdee_pro_monthly:monthly', 'PRO', 'MONTHLY'],
    ['postdee_pro_yearly:yearly', 'PRO', 'YEARLY'],
    ['postdee_starter_yearly:p1y', 'STARTER', 'YEARLY'],
    [' postdee_business_yearly:yearly ', 'BUSINESS', 'YEARLY']
  ] as const)('maps %s to %s %s with the default ids', (productId, plan, period) => {
    expect(readRevenueCatSubscriptionProduct(productId, defaults())).toEqual({ plan, period });
  });

  it.each([undefined, '', '   ', 'unknown_product', 'postdee_post100_caption50', 'postdee_pro', 'postdee_pro_yearly:a:b'])(
    'does not map %j', productId => {
      expect(readRevenueCatSubscriptionProduct(productId, defaults())).toBeUndefined();
    });

  it('uses configured ids and the defaults only for unset optional fields', () => {
    const config: RevenueCatSubscriptionProductConfig = {
      revenueCatStarterProductId: 'rc_starter_month',
      revenueCatProProductId: 'rc_pro_month',
      revenueCatStarterYearlyProductId: 'rc_starter_year'
    };
    expect(readRevenueCatSubscriptionProduct('rc_starter_month', config)).toEqual({ plan: 'STARTER', period: 'MONTHLY' });
    expect(readRevenueCatSubscriptionProduct('rc_starter_year:annual', config)).toEqual({ plan: 'STARTER', period: 'YEARLY' });
    expect(readRevenueCatSubscriptionProduct('postdee_pro_yearly', config)).toEqual({ plan: 'PRO', period: 'YEARLY' });
    expect(readRevenueCatSubscriptionProduct('postdee_business_monthly', config)).toEqual({ plan: 'BUSINESS', period: 'MONTHLY' });
    expect(readRevenueCatSubscriptionProduct('postdee_business_yearly', config)).toEqual({ plan: 'BUSINESS', period: 'YEARLY' });
    expect(readRevenueCatSubscriptionProduct('postdee_starter_yearly', config)).toBeUndefined();
    expect(readRevenueCatSubscriptionProduct('postdee_pro_monthly', config)).toBeUndefined();
  });

  it('accepts configured ids that already carry a base plan and prefers an exact match', () => {
    const config: RevenueCatSubscriptionProductConfig = {
      revenueCatStarterProductId: 'postdee_starter:monthly',
      revenueCatProProductId: 'postdee_pro:monthly',
      revenueCatProYearlyProductId: 'postdee_pro:yearly'
    };
    expect(readRevenueCatSubscriptionProduct('postdee_pro:yearly', config)).toEqual({ plan: 'PRO', period: 'YEARLY' });
    expect(readRevenueCatSubscriptionProduct('postdee_pro:monthly', config)).toEqual({ plan: 'PRO', period: 'MONTHLY' });
    expect(readRevenueCatSubscriptionProduct('postdee_starter', config)).toEqual({ plan: 'STARTER', period: 'MONTHLY' });
  });
});
