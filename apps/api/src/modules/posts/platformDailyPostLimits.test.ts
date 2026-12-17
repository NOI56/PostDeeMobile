import { describe, expect, it } from 'vitest';

import {
  countsTowardPlatformDailyLimit,
  findPlatformDailyLimitBreach,
  platformDailyDraftLimits,
  platformDailyLimitReachedResponse,
  platformDailyPostLimits,
  readPlatformDailyLimitEntitlements,
  readPlatformDailyLimitRange,
  readPlatformDailyLimitTimeMs,
  type PlannedPlatformPost,
  type PlatformDailyLimitPost
} from './platformDailyPostLimits.js';
import type { Platform } from './postStore.js';
import type { PlatformTarget } from './platformTargets.js';

const hour = 60 * 60 * 1000;
const nowMs = Date.parse('2026-11-24T00:00:00.000Z');
const at = (offsetMs: number) => new Date(nowMs + offsetMs).toISOString();
const account = (accountId: string, externalAccountId?: string): PlatformTarget => ({
  accountId, connectedAt: '2026-11-01T00:00:00.000Z', ...(externalAccountId ? { externalAccountId } : {})
});
const shopA = account('acct-a', 'tiktok-a');

let nextId = 0;
const stored = (
  platforms: Platform[],
  scheduledAt: string | undefined,
  overrides: Partial<PlatformDailyLimitPost> = {}
): PlatformDailyLimitPost => ({
  id: `post-${(nextId += 1)}`,
  platforms,
  status: 'QUEUED',
  createdAt: at(-48 * hour),
  ...(scheduledAt ? { scheduledAt } : {}),
  platformTargets: Object.fromEntries(platforms.map((platform) => [platform, shopA])),
  ...overrides
});
const planned = (platforms: Platform[], scheduledAt?: string, extra: Partial<PlannedPlatformPost> = {}): PlannedPlatformPost => ({
  platforms,
  ...(scheduledAt ? { scheduledAt } : {}),
  platformTargets: Object.fromEntries(platforms.map((platform) => [platform, shopA])),
  ...extra
});
const draft = { platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' as const } } };
const tiktokTimes = (count: number, startOffset: number, step = 10 * 60 * 1000) =>
  Array.from({ length: count }, (_, index) => stored(['TIKTOK'], at(startOffset + index * step)));

describe('daily per-platform post limits', () => {
  it('allows 15 posts per connected account on every platform and 5 TikTok inbox drafts (owner, 2026-11-24)', () => {
    expect(platformDailyPostLimits).toEqual({ TIKTOK: 15, YOUTUBE_SHORTS: 15, INSTAGRAM_REELS: 15, FACEBOOK_REELS: 15, THREADS: 15 });
    expect(platformDailyDraftLimits).toEqual({ TIKTOK: 5 });
    const entitlements = readPlatformDailyLimitEntitlements();
    expect(entitlements).toEqual({
      platformDailyPostLimits: { TIKTOK: 15, YOUTUBE_SHORTS: 15, INSTAGRAM_REELS: 15, FACEBOOK_REELS: 15, THREADS: 15 },
      platformDailyDraftLimits: { TIKTOK: 5 }
    });
    // Copies: an answer can never change the table.
    entitlements.platformDailyPostLimits.TIKTOK = 99;
    expect(platformDailyPostLimits.TIKTOK).toBe(15);
  });

  it('refuses the 16th post in any rolling 24 hours, counting scheduled posts on both sides', () => {
    const existing = tiktokTimes(15, 1 * hour);
    expect(findPlatformDailyLimitBreach({ existing: existing.slice(0, 14), planned: [planned(['TIKTOK'], at(5 * hour))], nowMs }))
      .toBeUndefined();
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['TIKTOK'], at(5 * hour))], nowMs }))
      .toEqual({ platform: 'TIKTOK', limit: 15, draft: false, plannedIndex: 0 });
    // Before every existing post, but within 24 hours of them.
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['TIKTOK'], at(30 * 60 * 1000))], nowMs }))
      .toMatchObject({ platform: 'TIKTOK' });
    // The window rolls: 23 hours after the first post it is still full, 24
    // hours after the first post that post has left the window.
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['TIKTOK'], at(24 * hour))], nowMs }))
      .toMatchObject({ platform: 'TIKTOK' });
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['TIKTOK'], at(25 * hour))], nowMs }))
      .toBeUndefined();
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['TIKTOK'], at(-23 * hour - 1))], nowMs }))
      .toBeUndefined();
  });

  it('never counts or refuses reminder platforms (posted by hand by the member)', () => {
    const reminderPlatforms: Platform[] = ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'];
    const existing = Array.from({ length: 30 }, (_, index) => stored(reminderPlatforms, at(hour + index * 60_000)));
    expect(existing.every((post) => reminderPlatforms.every((platform) => !countsTowardPlatformDailyLimit(post, platform))))
      .toBe(true);
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(reminderPlatforms, at(2 * hour))], nowMs }))
      .toBeUndefined();
    // Reminder posts never count toward the automatic Instagram either.
    expect(findPlatformDailyLimitBreach({
      existing: [...existing, ...Array.from({ length: 14 }, (_, index) => stored(['INSTAGRAM_REELS'], at(hour + index * 60_000)))],
      planned: [planned(['INSTAGRAM_REELS'], at(2 * hour))], nowMs
    })).toBeUndefined();
    expect(Object.keys(platformDailyPostLimits)).toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS']);
  });

  it('counts each platform and each connected account on its own', () => {
    const existing = tiktokTimes(15, hour);
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['YOUTUBE_SHORTS'], at(2 * hour))], nowMs }))
      .toBeUndefined();
    const otherSet = planned(['TIKTOK'], at(2 * hour), { platformTargets: { TIKTOK: account('acct-b', 'tiktok-b') } });
    expect(findPlatformDailyLimitBreach({ existing, planned: [otherSet], nowMs })).toBeUndefined();
    // The same TikTok account reconnected (new provider id) is the same account.
    const reconnected = planned(['TIKTOK'], at(2 * hour), { platformTargets: { TIKTOK: account('acct-a2', 'tiktok-a') } });
    expect(findPlatformDailyLimitBreach({ existing, planned: [reconnected], nowMs })).toMatchObject({ platform: 'TIKTOK' });
    // A multi-channel post is refused as a whole for its full platform.
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['YOUTUBE_SHORTS', 'TIKTOK'], at(2 * hour))], nowMs }))
      .toMatchObject({ platform: 'TIKTOK', plannedIndex: 0 });
  });

  it('refuses the 6th TikTok inbox draft but still lets other TikTok posts in', () => {
    const drafts = Array.from({ length: 5 }, (_, index) =>
      stored(['TIKTOK'], at(hour + index * hour), { platformSettings: draft.platformSettings }));
    expect(findPlatformDailyLimitBreach({ existing: drafts, planned: [planned(['TIKTOK'], at(8 * hour), draft)], nowMs }))
      .toEqual({ platform: 'TIKTOK', limit: 5, draft: true, plannedIndex: 0 });
    expect(findPlatformDailyLimitBreach({ existing: drafts, planned: [planned(['TIKTOK'], at(8 * hour))], nowMs }))
      .toBeUndefined();
    // Drafts count toward the 15 too.
    const posts = tiktokTimes(10, 10 * hour);
    expect(findPlatformDailyLimitBreach({ existing: [...drafts, ...posts], planned: [planned(['TIKTOK'], at(12 * hour))], nowMs }))
      .toMatchObject({ limit: 15, draft: false });
  });

  it('checks posts sent together all or nothing (a clip group)', () => {
    const group = Array.from({ length: 16 }, (_, index) => planned(['TIKTOK'], at(hour + index * hour)));
    expect(findPlatformDailyLimitBreach({ existing: [], planned: group.slice(0, 15), nowMs })).toBeUndefined();
    expect(findPlatformDailyLimitBreach({ existing: [], planned: group, nowMs })).toMatchObject({ platform: 'TIKTOK' });
    expect(findPlatformDailyLimitBreach({ existing: tiktokTimes(14, 2 * hour), planned: group.slice(0, 2), nowMs }))
      .toMatchObject({ platform: 'TIKTOK' });
  });

  it('leaves out cancelled, refunded and PostPeer-failed posts, and the post being moved', () => {
    const existing = tiktokTimes(15, hour);
    const refunded = [...existing.slice(0, 14), stored(['TIKTOK'], at(3 * hour), { refundedPlatforms: ['TIKTOK'] })];
    expect(findPlatformDailyLimitBreach({ existing: refunded, planned: [planned(['TIKTOK'], at(5 * hour))], nowMs }))
      .toBeUndefined();
    const postPeerFailed = [...existing.slice(0, 14), stored(['TIKTOK'], at(3 * hour), { status: 'FAILED' })];
    expect(findPlatformDailyLimitBreach({ existing: postPeerFailed, planned: [planned(['TIKTOK'], at(5 * hour))], nowMs }))
      .toBeUndefined();
    // PostProxy failures reached the platform unless their unit was returned.
    const postProxyFailed = [...existing.slice(0, 14),
      stored(['TIKTOK'], at(3 * hour), { status: 'FAILED', publishProvider: 'POSTPROXY' })];
    expect(findPlatformDailyLimitBreach({ existing: postProxyFailed, planned: [planned(['TIKTOK'], at(5 * hour))], nowMs }))
      .toMatchObject({ platform: 'TIKTOK' });
    expect(findPlatformDailyLimitBreach({ existing, planned: [planned(['TIKTOK'], at(5 * hour))], nowMs,
      excludePostIds: [existing[0]!.id] })).toBeUndefined();
  });

  it('never refuses because of a window that was already over the limit without the new post', () => {
    const crowded = Array.from({ length: 20 }, (_, index) => stored(['TIKTOK'], at(-72 * hour + index * 60_000)));
    expect(findPlatformDailyLimitBreach({ existing: crowded, planned: [planned(['TIKTOK'], at(hour))], nowMs }))
      .toBeUndefined();
  });

  it('reads when each stored post goes out', () => {
    expect(readPlatformDailyLimitTimeMs(stored(['TIKTOK'], at(5 * hour)), nowMs)).toBe(nowMs + 5 * hour);
    // Waiting or sending without a schedule: going out now.
    expect(readPlatformDailyLimitTimeMs(stored(['TIKTOK'], undefined), nowMs)).toBe(nowMs);
    expect(readPlatformDailyLimitTimeMs(stored(['TIKTOK'], undefined, { status: 'PUBLISHING' }), nowMs)).toBe(nowMs);
    expect(readPlatformDailyLimitTimeMs(stored(['TIKTOK'], undefined,
      { status: 'PUBLISHED', publishedAt: at(-3 * hour), updatedAt: at(-2 * hour) }), nowMs)).toBe(nowMs - 3 * hour);
    expect(readPlatformDailyLimitTimeMs(stored(['TIKTOK'], undefined,
      { status: 'PARTIAL_PUBLISHED', updatedAt: at(-2 * hour) }), nowMs)).toBe(nowMs - 2 * hour);
    expect(countsTowardPlatformDailyLimit(stored(['TIKTOK'], undefined), 'YOUTUBE_SHORTS')).toBe(false);
  });

  it('reads the stored posts within one window of the planned times', () => {
    expect(readPlatformDailyLimitRange([planned(['TIKTOK']), planned(['TIKTOK'], at(48 * hour))], nowMs))
      .toEqual({ from: at(-24 * hour), to: at(72 * hour) });
  });

  it('answers in the error body shape of the other refusals', () => {
    expect(platformDailyLimitReachedResponse({ platform: 'TIKTOK', limit: 15, draft: false, plannedIndex: 0 }, 2)).toEqual({
      status: 'error', code: 'PLATFORM_DAILY_LIMIT_REACHED',
      message: 'TikTok allows at most 15 posts per account in 24 hours. Choose another time.',
      platform: 'TIKTOK', limit: 15, accountSet: 2
    });
    expect(platformDailyLimitReachedResponse({ platform: 'TIKTOK', limit: 5, draft: true, plannedIndex: 0 }, null)).toEqual({
      status: 'error', code: 'PLATFORM_DAILY_LIMIT_REACHED',
      message: 'TikTok accepts at most 5 inbox drafts per account in 24 hours. Choose another time.',
      platform: 'TIKTOK', limit: 5, accountSet: null, draft: true
    });
  });
});
