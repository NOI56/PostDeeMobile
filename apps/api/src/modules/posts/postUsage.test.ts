import { describe, expect, it } from 'vitest';

import {
  countAllowancePostUnits,
  countCarriedUnitReturns,
  countCurrentMonthPosts,
  isCurrentMonthPost
} from './postUsage.js';

describe('post usage helpers', () => {
  it('counts only posts created in the current UTC month', () => {
    const now = new Date('2026-06-15T12:00:00.000Z');
    const posts = [
      { createdAt: '2026-06-01T00:00:00.000Z' },
      { createdAt: '2026-06-30T23:59:59.000Z' },
      { createdAt: '2026-05-31T23:59:59.000Z' },
      { createdAt: '2026-07-01T00:00:00.000Z' },
      { createdAt: 'not-a-date' }
    ];

    expect(countCurrentMonthPosts(posts, now)).toBe(2);
    expect(isCurrentMonthPost({ createdAt: '2026-06-15T00:00:00.000Z' }, now)).toBe(true);
    expect(isCurrentMonthPost({ createdAt: '2026-07-01T00:00:00.000Z' }, now)).toBe(false);
  });

  // A post scheduled on Nov 28 for Dec 3 that fails on Dec 3 returns its unit
  // to December, where the member can use it (2026-12-10).
  it('counts a monthly unit returned in a later month in the month it was returned', () => {
    const now = new Date('2026-12-05T00:00:00.000Z');
    expect(countCarriedUnitReturns([
      { postCreatedAt: '2026-11-28T10:00:00.000Z', returnedAt: '2026-12-03T09:00:00.000Z' },
      { postCreatedAt: '2026-10-02T10:00:00.000Z', returnedAt: '2026-12-01T00:00:00.000Z' },
      // Returned in the post's own month: refundedPlatforms already lowers that month.
      { postCreatedAt: '2026-12-02T10:00:00.000Z', returnedAt: '2026-12-03T09:00:00.000Z' },
      // Returned in another month.
      { postCreatedAt: '2026-11-01T10:00:00.000Z', returnedAt: '2026-11-30T23:59:59.999Z' },
      { postCreatedAt: '2026-11-28T10:00:00.000Z', returnedAt: '2027-01-01T00:00:00.000Z' }
    ], now)).toBe(2);
  });

  it('takes carried returns off the month without going below zero, and never off a welcome window', () => {
    const now = new Date('2026-12-05T00:00:00.000Z');
    const posts = [
      { createdAt: '2026-12-02T00:00:00.000Z', platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] },
      // Same-month refund: lowers its own month as before.
      { createdAt: '2026-12-03T00:00:00.000Z', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'], refundedPlatforms: ['TIKTOK'] },
      { createdAt: '2026-11-28T00:00:00.000Z', platforms: ['TIKTOK'] }
    ];
    expect(countAllowancePostUnits(posts, now)).toBe(4);
    expect(countAllowancePostUnits(posts, now, undefined, 1)).toBe(3);
    expect(countAllowancePostUnits(posts, now, undefined, 9)).toBe(0);
    const window = { start: '2026-11-20T00:00:00.000Z', end: '2026-12-20T00:00:00.000Z' };
    expect(countAllowancePostUnits(posts, now, window, 1)).toBe(5);
  });
});
