import { describe, expect, it } from 'vitest';

import type { Platform } from '../posts/postStore.js';
import {
  buildPostStatsSummary,
  computePostStatsGains,
  isPostStatsReadDue,
  rankPostStatsPosts,
  readCaptionPreview,
  readPercentChange,
  readPostStatsIntervalMs,
  readPostStatsRange,
  readPostStatsWindow,
  toUtcDay,
  type PostStatsDayRow
} from './postStatsMath.js';
import { readPostStatsTotals } from './postStatsMetrics.js';

const hourMs = 60 * 60 * 1000;
const dayMs = 24 * hourMs;

const row = (
  platformPublishId: string, day: string, views: number,
  { likes = 0, comments = 0, shares = 0, postId = `post-${platformPublishId}`, platform = 'TIKTOK' as Platform } = {}
): PostStatsDayRow => ({ platformPublishId, postId, platform, day, totals: { views, likes, comments, shares } });

describe('post stats days and ranges', () => {
  it('uses UTC calendar days, not the server or member time zone', () => {
    expect(toUtcDay(new Date('2026-12-01T23:59:59.999Z'))).toBe('2026-12-01');
    expect(toUtcDay(new Date('2026-12-02T00:00:00.000Z'))).toBe('2026-12-02');
    // 06:30 in Bangkok on 2 December is still 1 December in UTC.
    expect(toUtcDay('2026-12-02T06:30:00+07:00')).toBe('2026-12-01');
  });

  it('reads 7d by default, 7d, 30d and 90d explicitly, and refuses anything else', () => {
    expect(readPostStatsRange(undefined)).toBe('7d');
    expect(readPostStatsRange('7d')).toBe('7d');
    expect(readPostStatsRange('30d')).toBe('30d');
    expect(readPostStatsRange('90d')).toBe('90d');
    expect(readPostStatsRange('14d')).toBeNull();
    expect(readPostStatsRange('1y')).toBeNull();
    expect(readPostStatsRange(['7d'])).toBeNull();
  });

  it('builds the window ending today and the range before it', () => {
    const window = readPostStatsWindow(new Date('2026-12-01T05:00:00Z'), '7d');
    expect(window.days).toEqual([
      '2026-11-25', '2026-11-26', '2026-11-27', '2026-11-28', '2026-11-29', '2026-11-30', '2026-12-01'
    ]);
    expect(window).toMatchObject({ start: '2026-11-25', end: '2026-12-01', previousStart: '2026-11-18', previousEnd: '2026-11-24' });
    expect(readPostStatsWindow(new Date('2026-12-01T05:00:00Z'), '30d').days).toHaveLength(30);
  });

  it('builds a 90-day window and the 90 days before it', () => {
    const window = readPostStatsWindow(new Date('2026-12-01T05:00:00Z'), '90d');
    expect(window.days).toHaveLength(90);
    expect(window).toMatchObject({
      start: '2026-09-03', end: '2026-12-01', previousStart: '2026-06-05', previousEnd: '2026-09-02', fetchFrom: '2026-05-04'
    });
  });
});

describe('post stats gains', () => {
  it('counts the first snapshot in full on its day', () => {
    expect(computePostStatsGains([row('a', '2026-11-30', 120, { likes: 4 })]).map((gain) => gain.totals))
      .toEqual([{ views: 120, likes: 4, comments: 0, shares: 0 }]);
  });

  it('subtracts the latest earlier day row, across missing days', () => {
    const gains = computePostStatsGains([
      row('a', '2026-11-30', 300),
      row('a', '2026-11-26', 100),
      row('a', '2026-11-27', 180)
    ]);
    expect(gains.map((gain) => [gain.day, gain.totals.views])).toEqual([
      ['2026-11-26', 100], ['2026-11-27', 80], ['2026-11-30', 120]
    ]);
  });

  it('clamps a counter that went down to 0 for that day and counts later growth from the lower total', () => {
    const gains = computePostStatsGains([
      row('a', '2026-11-28', 100, { likes: 10 }),
      row('a', '2026-11-29', 90, { likes: 12 }),
      row('a', '2026-11-30', 95, { likes: 12 })
    ]);
    expect(gains.map((gain) => gain.totals)).toEqual([
      { views: 100, likes: 10, comments: 0, shares: 0 },
      { views: 0, likes: 2, comments: 0, shares: 0 },
      { views: 5, likes: 0, comments: 0, shares: 0 }
    ]);
  });

  it('keeps each platform post separate', () => {
    const gains = computePostStatsGains([row('a', '2026-11-29', 10), row('b', '2026-11-30', 7), row('a', '2026-11-30', 15)]);
    expect(gains.map((gain) => [gain.platformPublishId, gain.day, gain.totals.views])).toEqual([
      ['a', '2026-11-29', 10], ['a', '2026-11-30', 5], ['b', '2026-11-30', 7]
    ]);
  });

  it('gives a percent change with one decimal, null against a previous 0', () => {
    expect(readPercentChange(150, 100)).toBe(50);
    expect(readPercentChange(1, 3)).toBe(-66.7);
    expect(readPercentChange(2, 3)).toBe(-33.3);
    expect(readPercentChange(10, 0)).toBeNull();
    expect(readPercentChange(0, 0)).toBeNull();
    expect(readPercentChange(0, 10)).toBe(-100);
  });
});

describe('post stats summary', () => {
  const now = new Date('2026-12-01T10:00:00Z');

  it('sums gains per day in range, compares with the range before and splits by platform', () => {
    const summary = buildPostStatsSummary({
      now, range: '7d', updatedAt: '2026-12-01T09:00:00.000Z',
      rows: [
        // Baseline before both ranges: not counted, but later days subtract it.
        row('a', '2026-11-10', 1000, { likes: 50 }),
        row('a', '2026-11-20', 1100, { likes: 55 }),
        row('a', '2026-11-25', 1400, { likes: 60 }),
        row('a', '2026-12-01', 1500, { likes: 61, comments: 3 }),
        row('y', '2026-11-30', 40, { platform: 'YOUTUBE_SHORTS', postId: 'post-y', likes: 2 })
      ]
    });
    expect(summary).toMatchObject({
      status: 'ok', available: true, range: '7d', updatedAt: '2026-12-01T09:00:00.000Z',
      totals: { views: 440, likes: 8, comments: 3, shares: 0 },
      previousTotals: { views: 100, likes: 5, comments: 0, shares: 0 },
      change: { views: 340, likes: 60, comments: null, shares: null }
    });
    expect(summary.days).toEqual([
      { day: '2026-11-25', views: 300, likes: 5, comments: 0, shares: 0 },
      { day: '2026-11-26', views: 0, likes: 0, comments: 0, shares: 0 },
      { day: '2026-11-27', views: 0, likes: 0, comments: 0, shares: 0 },
      { day: '2026-11-28', views: 0, likes: 0, comments: 0, shares: 0 },
      { day: '2026-11-29', views: 0, likes: 0, comments: 0, shares: 0 },
      { day: '2026-11-30', views: 40, likes: 2, comments: 0, shares: 0 },
      { day: '2026-12-01', views: 100, likes: 1, comments: 3, shares: 0 }
    ]);
    expect(summary.platforms).toEqual([
      { platform: 'TIKTOK', views: 400, likes: 6, comments: 3, shares: 0, unavailable: [] },
      { platform: 'YOUTUBE_SHORTS', views: 40, likes: 2, comments: 0, shares: 0, unavailable: ['shares'] }
    ]);
  });

  it('lists every range it answers and puts Threads after the other apps', () => {
    const summary = buildPostStatsSummary({
      now, range: '90d',
      rows: [
        row('t', '2026-11-30', 70, { platform: 'THREADS', postId: 'post-t' }),
        row('f', '2026-11-30', 20, { platform: 'FACEBOOK_REELS', postId: 'post-f' }),
        row('a', '2026-11-30', 10)
      ]
    });
    expect(summary.ranges).toEqual(['7d', '30d', '90d']);
    expect(summary.platforms.map((entry) => entry.platform)).toEqual(['TIKTOK', 'FACEBOOK_REELS', 'THREADS']);
    expect(summary.totals.views).toBe(100);
  });

  it('answers zeros, null change and null updatedAt with no rows', () => {
    const summary = buildPostStatsSummary({ now, range: '30d', rows: [] });
    expect(summary).toMatchObject({
      range: '30d', updatedAt: null, totals: { views: 0, likes: 0, comments: 0, shares: 0 },
      change: { views: null, likes: null, comments: null, shares: null }, platforms: []
    });
    expect(summary.days).toHaveLength(30);
  });

  it('ranks posts by views gained in range, at most 50, with an 80-character caption preview helper', () => {
    const rows = [
      row('a1', '2026-11-20', 500, { postId: 'p1' }),
      row('a1', '2026-11-30', 520, { postId: 'p1' }),
      row('b1', '2026-11-30', 90, { postId: 'p2' }),
      row('b2', '2026-12-01', 30, { postId: 'p2', platform: 'INSTAGRAM_REELS', shares: 4 }),
      row('c1', '2026-11-01', 9000, { postId: 'p3' })
    ];
    expect(rankPostStatsPosts({ rows, now, range: '7d' })).toEqual([
      { postId: 'p2', totals: { views: 120, likes: 0, comments: 0, shares: 4 }, platforms: [
        { platform: 'TIKTOK', views: 90, likes: 0, comments: 0, shares: 0, unavailable: [] },
        { platform: 'INSTAGRAM_REELS', views: 30, likes: 0, comments: 0, shares: 4, unavailable: [] }
      ] },
      { postId: 'p1', totals: { views: 20, likes: 0, comments: 0, shares: 0 }, platforms: [
        { platform: 'TIKTOK', views: 20, likes: 0, comments: 0, shares: 0, unavailable: [] }
      ] }
    ]);
    const many = Array.from({ length: 60 }, (_, index) => row(`r${index}`, '2026-12-01', index, { postId: `m${index}` }));
    const ranked = rankPostStatsPosts({ rows: many, now, range: '7d' });
    expect(ranked).toHaveLength(50);
    expect(ranked[0]!.postId).toBe('m59');
    expect(readCaptionPreview(`  ${'ก'.repeat(100)}  `)).toBe('ก'.repeat(80));
    expect(readCaptionPreview('😀'.repeat(90))).toBe('😀'.repeat(80));
  });
});

describe('post stats read rhythm', () => {
  const published = new Date('2026-12-01T00:00:00Z');
  const at = (ms: number) => new Date(published.getTime() + ms);

  it('follows PostProxy: first after an hour, 2 h to 48 h, 6 h to 7 days, daily to 30 days, then never', () => {
    expect(readPostStatsIntervalMs(30 * 60_000)).toBeUndefined();
    expect(readPostStatsIntervalMs(hourMs)).toBe(2 * hourMs);
    expect(readPostStatsIntervalMs(47 * hourMs)).toBe(2 * hourMs);
    expect(readPostStatsIntervalMs(48 * hourMs)).toBe(6 * hourMs);
    expect(readPostStatsIntervalMs(7 * dayMs - 1)).toBe(6 * hourMs);
    expect(readPostStatsIntervalMs(7 * dayMs)).toBe(dayMs);
    expect(readPostStatsIntervalMs(30 * dayMs - 1)).toBe(dayMs);
    expect(readPostStatsIntervalMs(30 * dayMs)).toBeUndefined();
  });

  it('is due when never checked or the interval passed (10 minutes of slack for the hourly run)', () => {
    expect(isPostStatsReadDue({ publishedAt: published, now: at(30 * 60_000) })).toBe(false);
    expect(isPostStatsReadDue({ publishedAt: published, now: at(hourMs) })).toBe(true);
    expect(isPostStatsReadDue({ publishedAt: published, checkedAt: at(hourMs), now: at(2 * hourMs) })).toBe(false);
    expect(isPostStatsReadDue({ publishedAt: published, checkedAt: at(hourMs), now: at(3 * hourMs - 9 * 60_000) })).toBe(true);
    expect(isPostStatsReadDue({ publishedAt: published, checkedAt: at(3 * dayMs), now: at(3 * dayMs + 5 * hourMs) })).toBe(false);
    expect(isPostStatsReadDue({ publishedAt: published, checkedAt: at(3 * dayMs), now: at(3 * dayMs + 6 * hourMs) })).toBe(true);
    expect(isPostStatsReadDue({ publishedAt: published, checkedAt: at(10 * dayMs), now: at(10 * dayMs + 23 * hourMs) })).toBe(false);
    expect(isPostStatsReadDue({ publishedAt: published, now: at(31 * dayMs) })).toBe(false);
  });
});

describe('post stats metric mapping', () => {
  const snapshot = (stats: Record<string, number>, rawStats: Record<string, number> | null = null) =>
    ({ stats, rawStats, recordedAt: '2026-12-01T00:00:00.000Z' });

  it('reads PostProxy normalized stats per platform', () => {
    expect(readPostStatsTotals('TIKTOK', snapshot({ impressions: 900, likes: 80, comments: 7, shares: 5, reach: 700 })))
      .toEqual({ views: 900, likes: 80, comments: 7, shares: 5 });
    expect(readPostStatsTotals('FACEBOOK_REELS', snapshot({ impressions: 300, clicks: 9, likes: 20, comments: 2, shares: 1 })))
      .toEqual({ views: 300, likes: 20, comments: 2, shares: 1 });
  });

  it('never reports YouTube shares and reads Instagram shares from raw stats', () => {
    expect(readPostStatsTotals('YOUTUBE_SHORTS', snapshot({ impressions: 50, likes: 3, comments: 1, saved: 2, shares: 9 })))
      .toEqual({ views: 50, likes: 3, comments: 1, shares: 0 });
    expect(readPostStatsTotals('INSTAGRAM_REELS', snapshot(
      { impressions: 1523, likes: 102, comments: 15, saved: 12 },
      { views: 1523, likes: 102, comments: 15, shares: 6, reach: 1000 }
    ))).toEqual({ views: 1523, likes: 102, comments: 15, shares: 6 });
  });

  it('falls back to raw platform names and leaves missing numbers at 0', () => {
    expect(readPostStatsTotals('TIKTOK', snapshot({}, { view_count: 10, like_count: 2, comment_count: 1, share_count: 3 })))
      .toEqual({ views: 10, likes: 2, comments: 1, shares: 3 });
    expect(readPostStatsTotals('FACEBOOK_REELS', snapshot({}, { post_media_view: 44 })))
      .toEqual({ views: 44, likes: 0, comments: 0, shares: 0 });
  });
});
