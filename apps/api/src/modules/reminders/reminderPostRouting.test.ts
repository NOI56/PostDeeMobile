import type { Request, Response } from 'express';
import { describe, expect, it, vi } from 'vitest';

import type { Platform, QueuedPost } from '../posts/postStore.js';
import { SocialAccountLockedError } from '../socialConnections/socialConnectionStore.js';
import {
  dropReminderPlatformItems,
  ensureReminderRows,
  readPublicReminderPost,
  readPublicReminderResult,
  readReminderPostUnitFields,
  routeReminderPost,
  type ReminderPostChannels
} from './reminderPostRouting.js';

const fakeResponse = () => {
  const answer: { status?: number; body?: unknown } = {};
  const response = {
    status: (code: number) => { answer.status = code; return response; },
    json: (body: unknown) => { answer.body = body; return response; }
  } as unknown as Response;
  return { response, answer };
};
const channels = (read: ReminderPostChannels['readReminderPlatforms'], enabled = true): ReminderPostChannels => ({
  enabled, readReminderPlatforms: read, resolvePlatformTarget: vi.fn()
});
const appRequest = (platformsHeader?: string) =>
  ({ get: (name: string) => (name.toLowerCase() === 'x-postdee-platforms' ? platformsHeader : undefined) }) as unknown as Request;
const routeInput = (platforms: Platform[], header = 'REMINDER') => ({
  request: appRequest(header), userId: 'user-1', platforms, accountSet: undefined, accountLimit: 1, platformSettings: {}
});

describe('reminder post routing', () => {
  it('answers a failed lookup like the account lookup and a locked set with SOCIAL_ACCOUNT_LOCKED', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const failed = fakeResponse();
    await expect(routeReminderPost(channels(async () => { throw new Error('database down'); }),
      routeInput(['INSTAGRAM_REELS']), failed.response)).resolves.toBeUndefined();
    expect(failed.answer).toEqual({ status: 503, body: expect.objectContaining({ code: 'PLATFORM_TARGET_LOOKUP_FAILED' }) });

    const locked = fakeResponse();
    await expect(dropReminderPlatformItems(channels(async () => { throw new SocialAccountLockedError(); }),
      { userId: 'user-1', items: [{ platforms: ['INSTAGRAM_REELS'] as Platform[] }], accountLimit: 1 }, locked.response))
      .resolves.toBe(false);
    expect(locked.answer).toEqual({ status: 409, body: expect.objectContaining({ code: 'SOCIAL_ACCOUNT_LOCKED' }) });
  });

  it('routes a post of reminder channels only and leaves other posts to the member provider', async () => {
    const reminderOnly = channels(async ({ platforms }) => platforms.filter((platform) => platform === 'INSTAGRAM_REELS'));
    const { response, answer } = fakeResponse();
    const routed = await routeReminderPost(reminderOnly, routeInput(['INSTAGRAM_REELS']), response);
    expect(routed?.reminder).toEqual({ publishProvider: 'REMINDER', resolvePlatformTarget: reminderOnly.resolvePlatformTarget });
    await expect(routeReminderPost(reminderOnly, routeInput(['TIKTOK']), response)).resolves.toEqual({});
    await expect(routeReminderPost(undefined, routeInput(['INSTAGRAM_REELS']), response)).resolves.toEqual({});
    expect(answer).toEqual({});

    const mixed = fakeResponse();
    await expect(routeReminderPost(reminderOnly, routeInput(['INSTAGRAM_REELS', 'TIKTOK']), mixed.response)).resolves.toBeUndefined();
    expect(mixed.answer).toEqual({ status: 409, body: expect.objectContaining({ code: 'REMINDER_CHANNEL_SEPARATE_POST' }) });
  });

  it('drops reminder platforms and posts left with none from the daily-limit check', async () => {
    const items: Array<{ platforms: Platform[]; accountSet?: number; label: string }> = [
      { platforms: ['INSTAGRAM_REELS'], label: 'reminder only' },
      { platforms: ['INSTAGRAM_REELS', 'TIKTOK'], accountSet: 2, label: 'mixed' },
      { platforms: ['TIKTOK'], label: 'automatic' }
    ];
    const read = vi.fn(async ({ platforms }: { platforms: Platform[] }) =>
      platforms.filter((platform) => platform === 'INSTAGRAM_REELS'));
    const { response } = fakeResponse();
    await expect(dropReminderPlatformItems(channels(read), { userId: 'user-1', items, accountLimit: 3 }, response)).resolves.toBe(true);
    expect(items).toEqual([
      { platforms: ['TIKTOK'], accountSet: 2, label: 'mixed' },
      { platforms: ['TIKTOK'], label: 'automatic' }
    ]);
    expect(read).toHaveBeenCalledWith({ userId: 'user-1', platforms: ['INSTAGRAM_REELS', 'TIKTOK'], accountSet: 2, accountLimit: 3 });
  });

  it('counts no unit for Pro and Business reminder posts only', () => {
    expect(readReminderPostUnitFields(true, 'PRO')).toEqual({ unitFree: true });
    expect(readReminderPostUnitFields(true, 'BUSINESS')).toEqual({ unitFree: true });
    expect(readReminderPostUnitFields(true, 'STARTER')).toEqual({});
    expect(readReminderPostUnitFields(true, 'BASIC')).toEqual({});
    expect(readReminderPostUnitFields(false, 'PRO')).toEqual({});
  });

  it('adds waiting rows back for a replayed reminder post only', async () => {
    const ensurePending = vi.fn(async () => {});
    const post = { id: 'post-1', userId: 'user-1', platforms: ['INSTAGRAM_REELS'], publishProvider: 'REMINDER' } as QueuedPost;
    const now = new Date('2026-12-16T03:00:00.000Z');
    await expect(ensureReminderRows({ ensurePending }, post, now)).resolves.toBe(true);
    expect(ensurePending).toHaveBeenCalledWith({
      postId: 'post-1', userId: 'user-1', platforms: ['INSTAGRAM_REELS'], dueAt: now.toISOString()
    });
    await expect(ensureReminderRows({ ensurePending }, { ...post, publishProvider: 'POSTPROXY' }, now)).resolves.toBe(false);
    expect(ensurePending).toHaveBeenCalledOnce();
  });

  it('shapes public reminder answers', () => {
    expect(readPublicReminderPost('REMINDER')).toEqual({ deliveryMode: 'REMINDER' });
    expect(readPublicReminderPost('POSTPROXY')).toEqual({});
    expect(readPublicReminderResult('PENDING', undefined)).toEqual({});
    expect(readPublicReminderResult('PENDING', {})).toEqual({ deliveryMode: 'REMINDER', memberAction: 'WAITING' });
    expect(readPublicReminderResult('PENDING', { notifiedAt: '2026-12-16T03:00:00.000Z' })).toEqual({
      deliveryMode: 'REMINDER', memberAction: 'DUE', memberNotifiedAt: '2026-12-16T03:00:00.000Z'
    });
    expect(readPublicReminderResult('PUBLISHED', {
      notifiedAt: '2026-12-16T03:00:00.000Z', confirmedAt: '2026-12-16T04:00:00.000Z', result: 'POSTED'
    })).toEqual({ deliveryMode: 'REMINDER', memberAction: 'POSTED', memberNotifiedAt: '2026-12-16T03:00:00.000Z',
      memberConfirmedAt: '2026-12-16T04:00:00.000Z' });
    // Failed before the push: PostDee could not send it.
    expect(readPublicReminderResult('FAILED', {})).toEqual({ deliveryMode: 'REMINDER' });
  });
});
