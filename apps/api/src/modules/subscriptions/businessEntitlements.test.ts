import { describe, expect, it } from 'vitest';

import {
  canSchedulePosts,
  hasUnlimitedPosts,
  maxExtraAccountSetsByPlan,
  maxProfileLinksByPlan,
  maxSocialAccountSetsByPlan,
  maxScheduleAheadDaysByPlan,
  monthlyAiCaptionGenerationLimits,
  monthlyPostUnitLimits,
  readPlanLabel,
  readRealClipCaptionMode,
  readSocialAccountEntitlements
} from './subscriptionEntitlements.js';
import { createSubscriptionStore, type SubscriptionPlan } from './subscriptionStore.js';

describe('Business monthly entitlements', () => {
  it('keeps each existing allowance and gives Business 700 posts a month', () => {
    // Basic has no monthly allowance since 2026-12-07 (one-time welcome grant).
    // Business: 700 since 2026-12-09 (unlimited from 2026-11-24); no plan is unlimited.
    expect(monthlyPostUnitLimits).toEqual({ BASIC: 0, STARTER: 120, PRO: 250, BUSINESS: 700 });
    expect((['BASIC', 'STARTER', 'PRO', 'BUSINESS'] as const).filter(hasUnlimitedPosts)).toEqual([]);
    expect(monthlyAiCaptionGenerationLimits).toEqual({ BASIC: 0, STARTER: 50, PRO: 120, BUSINESS: 220 });
    expect(maxProfileLinksByPlan).toEqual({ BASIC: 2, STARTER: 7, PRO: 20, BUSINESS: 50 });
  });

  it('includes exactly one account set on every plan; more sets are only bought', () => {
    expect(maxSocialAccountSetsByPlan).toEqual({ BASIC: 1, STARTER: 1, PRO: 1, BUSINESS: 1 });
    expect(readSocialAccountEntitlements('BUSINESS', true)).toEqual({
      socialAccountSets: 1, socialAccountSetsByPlan: { BASIC: 1, STARTER: 1, PRO: 1, BUSINESS: 1 }
    });
    expect(readSocialAccountEntitlements('PRO', false)).toEqual({ socialAccountSets: 1 });
  });

  it('lets Pro buy 1 extra set and Business 5; Starter and Basic none (2026-12-09)', () => {
    expect(maxExtraAccountSetsByPlan).toEqual({ BASIC: 0, STARTER: 0, PRO: 1, BUSINESS: 5 });
  });

  it('inherits the current Pro scheduling and real-clip caption capability', () => {
    const plan = 'BUSINESS' as SubscriptionPlan;
    expect(canSchedulePosts(plan)).toBe(true);
    expect(maxScheduleAheadDaysByPlan[plan]).toBe(30);
    expect(readRealClipCaptionMode(plan)).toBe('AUDIO_WITH_FRAMES');
    expect(readPlanLabel(plan)).toBe('Business');
  });

  it('gives Basic AI captions only while its welcome grant is active', () => {
    expect(readRealClipCaptionMode('BASIC')).toBeUndefined();
    expect(readRealClipCaptionMode('BASIC', true)).toBe('AUDIO_WITH_FRAMES');
    expect(readRealClipCaptionMode('STARTER', false)).toBe('AUDIO_WITH_FRAMES');
  });

  it('persists a Business purchase and falls back to Basic at its unchanged paid-period boundary', async () => {
    let instant = '2026-11-02T00:00:00.000Z';
    const store = createSubscriptionStore({ now: () => instant });
    const user = { id: 'business-owner', provider: 'firebase' as const };
    const result = await store.activatePlan(user, 'BUSINESS', {
      billingSubscriptionId: 'revenuecat:business-owner', currentPeriodEnd: '2026-12-02T00:00:00.000Z'
    });
    expect(result).toMatchObject({ plan: 'BUSINESS', status: 'ACTIVE', currentPeriodEnd: '2026-12-02T00:00:00.000Z' });
    expect(await store.getPlan(user)).toBe('BUSINESS');
    instant = '2026-12-02T00:00:00.000Z';
    expect(await store.getPlan(user)).toBe('BASIC');
  });

});
