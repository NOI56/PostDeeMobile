import type { Request, Response } from 'express';
import { describe, expect, it, vi } from 'vitest';

import type { Platform, QueuedPost } from '../posts/postStore.js';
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
const channels = (enabled = true): ReminderPostChannels => ({ enabled, resolvePlatformTarget: vi.fn() });
const appRequest = (platformsHeader?: string) =>
  ({ get: (name: string) => (name.toLowerCase() === 'x-postdee-platforms' ? platformsHeader : undefined) }) as unknown as Request;
const newAppHeader = 'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP';
const routeInput = (platforms: Platform[], header = newAppHeader) => ({ request: appRequest(header), platforms });

describe('reminder post routing', () => {
  it('routes a post of reminder platforms only, with the reminder account lookup', () => {
    const enabled = channels();
    for (const platforms of [['INSTAGRAM_PERSONAL'], ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'],
      ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']] as Platform[][]) {
      const { response, answer } = fakeResponse();
      expect(routeReminderPost(enabled, routeInput(platforms), response)?.reminder)
        .toEqual({ publishProvider: 'REMINDER', resolvePlatformTarget: enabled.resolvePlatformTarget });
      expect(answer).toEqual({});
    }
  });

  it('leaves automatic posts to the member provider, whatever the header or the switch', () => {
    const { response, answer } = fakeResponse();
    for (const platforms of [['TIKTOK'], ['INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS']] as Platform[][]) {
      expect(routeReminderPost(channels(), routeInput(platforms), response)).toEqual({});
      expect(routeReminderPost(channels(false), routeInput(platforms, 'THREADS'), response)).toEqual({});
      expect(routeReminderPost(undefined, routeInput(platforms, ''), response)).toEqual({});
    }
    expect(answer).toEqual({});
  });

  it.each([
    ['an automatic and a reminder platform', ['INSTAGRAM_REELS', 'INSTAGRAM_PERSONAL'], newAppHeader, true,
      'REMINDER_CHANNEL_SEPARATE_POST'],
    ['TikTok and a Facebook group', ['TIKTOK', 'FACEBOOK_GROUP'], newAppHeader, true, 'REMINDER_CHANNEL_SEPARATE_POST'],
    ['no header', ['INSTAGRAM_PERSONAL'], '', true, 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED'],
    ['the Play build', ['INSTAGRAM_PERSONAL'], 'THREADS', true, 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED'],
    ['the retired REMINDER token', ['FACEBOOK_PROFILE'], 'THREADS,REMINDER', true, 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED'],
    ['a platform the app does not name', ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'], 'THREADS,FACEBOOK_PROFILE', true,
      'REMINDER_CHANNEL_APP_UPDATE_REQUIRED'],
    ['an unnamed platform in a mixed post', ['TIKTOK', 'FACEBOOK_GROUP'], 'THREADS', true, 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED'],
    ['the switch off', ['INSTAGRAM_PERSONAL'], newAppHeader, false, 'REMINDER_CHANNELS_DISABLED']
  ] as const)('refuses %s with 409', (_name, platforms, header, enabled, code) => {
    const { response, answer } = fakeResponse();
    expect(routeReminderPost(channels(enabled), routeInput([...platforms], header), response)).toBeUndefined();
    expect(answer).toEqual({ status: 409, body: expect.objectContaining({ code }) });
  });

  it('refuses reminder platforms with 409 REMINDER_CHANNELS_DISABLED where reminders are not wired', () => {
    const { response, answer } = fakeResponse();
    expect(routeReminderPost(undefined, routeInput(['INSTAGRAM_PERSONAL']), response)).toBeUndefined();
    expect(answer).toEqual({ status: 409, body: expect.objectContaining({ code: 'REMINDER_CHANNELS_DISABLED' }) });
  });

  it('drops reminder platforms and posts left with none from the daily-limit check', () => {
    const items: Array<{ platforms: Platform[]; accountSet?: number; label: string }> = [
      { platforms: ['INSTAGRAM_PERSONAL'], label: 'reminder only' },
      { platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'], label: 'two reminder kinds' },
      { platforms: ['INSTAGRAM_PERSONAL', 'TIKTOK'], accountSet: 2, label: 'mixed' },
      { platforms: ['TIKTOK', 'INSTAGRAM_REELS'], label: 'automatic' }
    ];
    dropReminderPlatformItems(items);
    expect(items).toEqual([
      { platforms: ['TIKTOK'], accountSet: 2, label: 'mixed' },
      { platforms: ['TIKTOK', 'INSTAGRAM_REELS'], label: 'automatic' }
    ]);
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
    const post = { id: 'post-1', userId: 'user-1', platforms: ['INSTAGRAM_PERSONAL'], publishProvider: 'REMINDER' } as QueuedPost;
    const now = new Date('2026-12-16T03:00:00.000Z');
    await expect(ensureReminderRows({ ensurePending }, post, now)).resolves.toBe(true);
    expect(ensurePending).toHaveBeenCalledWith({
      postId: 'post-1', userId: 'user-1', platforms: ['INSTAGRAM_PERSONAL'], dueAt: now.toISOString()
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
