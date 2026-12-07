import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { createPostStore } from '../posts/postStore.js';
import { createInMemoryRealClipCaptionUsageStore } from '../captions/captionUsageStore.js';
import { createInMemoryFreeWelcomeGrantStore, type FreeWelcomeGrantStore } from './freeWelcomeGrant.js';

// Free plan welcome grant through the app: billing status, POST /posts and
// account deletion (owner decision 2026-12-07).
const ownedUploadKey = (userId: string, fileName: string) =>
  'uploads/' + encodeURIComponent(userId) + '/clip/' + fileName;

const fixture = (options: { grants?: FreeWelcomeGrantStore; start?: string } = {}) => {
  let clock = new Date(options.start ?? '2026-12-07T10:00:00.000Z');
  const postStore = createPostStore();
  const usage = createInMemoryRealClipCaptionUsageStore();
  const app = createApp({
    now: () => clock,
    postStore,
    realClipCaptionUsageStore: usage,
    freeWelcomeGrantStore: options.grants ?? createInMemoryFreeWelcomeGrantStore()
  });
  const as = (test: request.Test, userId: string, phone?: string | false, plan?: string) => {
    test.set('x-postdee-user-id', userId);
    if (phone !== false) {
      test.set('x-postdee-phone-verified', 'true');
      if (phone) test.set('x-postdee-phone-number', phone);
    }
    if (plan) test.set('x-postdee-subscription-plan', plan);
    return test;
  };
  let fileIndex = 0;
  return {
    app, postStore, usage,
    setClock: (value: string) => { clock = new Date(value); },
    subscription: async (userId: string, phone?: string | false, plan?: string) =>
      (await as(request(app).get('/billing/subscription'), userId, phone, plan).expect(200)).body.subscription,
    post: (userId: string, platforms: string[], phone?: string | false, plan?: string) =>
      as(request(app).post('/posts'), userId, phone, plan).send({
        caption: 'Welcome post',
        videoS3Key: ownedUploadKey(userId, `clip-${fileIndex += 1}.mp4`),
        platforms
      })
  };
};

describe('free welcome grant in billing status', () => {
  it('asks for a phone number before anything is claimed', async () => {
    const { subscription } = fixture();
    expect(await subscription('seller-unverified', false)).toMatchObject({
      plan: 'BASIC', monthlyPostLimit: 0, baseMonthlyPostLimit: 0, remainingPostsThisMonth: 0,
      availablePostUnits: 0, usedPostsThisMonth: 0, monthlyAiCaptionLimit: 0, requiresPhoneVerification: true,
      canUseFreePostQuota: false, canUseAiCaptions: false,
      freeWelcome: { postUnits: 5, aiCaptions: 5, days: 30, status: 'PHONE_REQUIRED', startedAt: null,
        expiresAt: null, remainingPostUnits: 0, remainingAiCaptions: 0 }
    });
  });

  it('starts the grant at first sight after verification and reports it with the legacy fields', async () => {
    const { subscription, setClock } = fixture();
    const first = await subscription('seller-active', '+66811111111');
    expect(first).toMatchObject({
      plan: 'BASIC', monthlyPostLimit: 5, baseMonthlyPostLimit: 5, remainingPostsThisMonth: 5, availablePostUnits: 5,
      usedPostsThisMonth: 0, monthlyAiCaptionLimit: 5, requiresPhoneVerification: false, canUseFreePostQuota: true,
      canUseAiCaptions: true, canSchedule: false,
      // The calendar reset stays for older builds; the new app ignores it for Basic.
      monthlyQuotaResetsAt: '2027-01-01T00:00:00.000Z',
      freeWelcome: { postUnits: 5, aiCaptions: 5, days: 30, status: 'ACTIVE',
        startedAt: '2026-12-07T10:00:00.000Z', expiresAt: '2027-01-06T10:00:00.000Z',
        remainingPostUnits: 5, remainingAiCaptions: 5 }
    });
    setClock('2026-12-20T00:00:00.000Z');
    expect((await subscription('seller-active', '+66811111111')).freeWelcome)
      .toMatchObject({ status: 'ACTIVE', startedAt: '2026-12-07T10:00:00.000Z' });
  });

  it('reports an expired grant with nothing left', async () => {
    const { subscription, post, setClock } = fixture();
    await post('seller-expired', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111112').expect(201);
    setClock('2027-01-06T10:00:00.000Z');
    expect(await subscription('seller-expired', '+66811111112')).toMatchObject({
      monthlyPostLimit: 0, baseMonthlyPostLimit: 0, remainingPostsThisMonth: 0, availablePostUnits: 0,
      usedPostsThisMonth: 2, monthlyAiCaptionLimit: 0, canUseFreePostQuota: false, canUseAiCaptions: false,
      freeWelcome: { status: 'EXPIRED', startedAt: '2026-12-07T10:00:00.000Z', expiresAt: '2027-01-06T10:00:00.000Z',
        remainingPostUnits: 0, remainingAiCaptions: 0 }
    });
  });

  it('reports a number already used by another account', async () => {
    const { subscription } = fixture();
    await subscription('seller-first', '+66811111113');
    expect(await subscription('seller-second', '+66811111113')).toMatchObject({
      monthlyPostLimit: 0, remainingPostsThisMonth: 0, availablePostUnits: 0, usedPostsThisMonth: 0,
      monthlyAiCaptionLimit: 0, canUseFreePostQuota: false, canUseAiCaptions: false, requiresPhoneVerification: false,
      freeWelcome: { status: 'PHONE_ALREADY_USED', startedAt: null, expiresAt: null,
        remainingPostUnits: 0, remainingAiCaptions: 0 }
    });
  });

  it('never claims for a paid plan and leaves its fields unchanged', async () => {
    const grants = createInMemoryFreeWelcomeGrantStore();
    const claim = vi.spyOn(grants, 'claim');
    const { subscription } = fixture({ grants });
    expect(await subscription('seller-paid', '+66811111114', 'STARTER')).toMatchObject({
      plan: 'STARTER', monthlyPostLimit: 120, remainingPostsThisMonth: 120, monthlyAiCaptionLimit: 50,
      canUseFreePostQuota: false, canUseAiCaptions: true,
      freeWelcome: { status: 'NOT_APPLICABLE', startedAt: null, expiresAt: null, remainingPostUnits: 0, remainingAiCaptions: 0 }
    });
    expect(claim).not.toHaveBeenCalled();
  });

  it('counts welcome AI caption credits used', async () => {
    const { subscription, usage } = fixture();
    await subscription('seller-captions', '+66811111115');
    await usage.reserve({ userId: 'seller-captions', monthKey: 'free-welcome', limit: 5, units: 2 });
    expect((await subscription('seller-captions', '+66811111115')).freeWelcome).toMatchObject({ remainingAiCaptions: 3 });
  });

  it('still answers when the grant cannot be read, with nothing usable', async () => {
    const { subscription } = fixture({ grants: { claim: async () => { throw new Error('database down'); } } });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    expect(await subscription('seller-store-down', '+66811111116')).toMatchObject({
      plan: 'BASIC', monthlyPostLimit: 0, remainingPostsThisMonth: 0, canUseFreePostQuota: false, canUseAiCaptions: false,
      freeWelcome: { status: 'NOT_APPLICABLE', remainingPostUnits: 0 }
    });
    errors.mockRestore();
  });
});

describe('free welcome grant in POST /posts', () => {
  it('allows 5 units inside the window and refuses the 6th', async () => {
    const { post, subscription } = fixture();
    await post('seller-five', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], '+66811111120').expect(201);
    await post('seller-five', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111120').expect(201);
    const refused = await post('seller-five', ['TIKTOK'], '+66811111120').expect(402);
    expect(refused.body).toEqual({ status: 'error', code: 'POST_LIMIT_REACHED',
      message: 'The free post credits are used up. Choose a plan to keep posting.', freeWelcomeStatus: 'ACTIVE' });
    expect(refused.body.message).not.toMatch(/month/i);
    expect(await subscription('seller-five', '+66811111120')).toMatchObject({
      usedPostsThisMonth: 5, remainingPostsThisMonth: 0, availablePostUnits: 0, canUseFreePostQuota: true,
      freeWelcome: { status: 'ACTIVE', remainingPostUnits: 0 }
    });
  });

  it('refuses a post that needs more units than are left', async () => {
    const { post } = fixture();
    await post('seller-partial', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], '+66811111121').expect(201);
    await post('seller-partial', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], '+66811111121').expect(402);
    await post('seller-partial', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111121').expect(201);
  });

  it('keeps asking for phone verification first', async () => {
    const { post } = fixture();
    const response = await post('seller-no-phone', ['TIKTOK'], false).expect(403);
    expect(response.body.code).toBe('PHONE_VERIFICATION_REQUIRED');
  });

  it('refuses every post after the grant expires', async () => {
    const { post, setClock } = fixture();
    await post('seller-late', ['TIKTOK'], '+66811111122').expect(201);
    setClock('2027-01-06T10:00:00.000Z');
    const refused = await post('seller-late', ['TIKTOK'], '+66811111122').expect(402);
    expect(refused.body).toMatchObject({ code: 'POST_LIMIT_REACHED', freeWelcomeStatus: 'EXPIRED' });
    expect(refused.body.message).toContain('expired');
  });

  it('refuses a number that already received the grant', async () => {
    const { post } = fixture();
    await post('seller-owner', ['TIKTOK'], '+66811111123').expect(201);
    const refused = await post('seller-copy', ['TIKTOK'], '+66811111123').expect(402);
    expect(refused.body).toMatchObject({ code: 'POST_LIMIT_REACHED', freeWelcomeStatus: 'PHONE_ALREADY_USED' });
  });

  it('gives a unit back when the post never reached a platform', async () => {
    const { post, postStore, subscription } = fixture();
    const first = await post('seller-refund', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], '+66811111124').expect(201);
    await post('seller-refund', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111124').expect(201);
    await post('seller-refund', ['TIKTOK'], '+66811111124').expect(402);
    expect(await postStore.refundProviderPlatform?.({ postId: first.body.post.id, userId: 'seller-refund', platform: 'TIKTOK' }))
      .toBe(true);
    expect((await subscription('seller-refund', '+66811111124')).freeWelcome).toMatchObject({ remainingPostUnits: 1 });
    await post('seller-refund', ['TIKTOK'], '+66811111124').expect(201);
  });

  it('does not count posts made before the grant started', async () => {
    const { post, setClock, subscription } = fixture({ start: '2026-12-01T00:00:00.000Z' });
    // Posted on a paid plan before the member was first seen on Basic.
    await post('seller-earlier', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], '+66811111125', 'STARTER').expect(201);
    setClock('2026-12-05T00:00:00.000Z');
    expect(await subscription('seller-earlier', '+66811111125')).toMatchObject({
      usedPostsThisMonth: 0, remainingPostsThisMonth: 5,
      freeWelcome: { status: 'ACTIVE', startedAt: '2026-12-05T00:00:00.000Z', remainingPostUnits: 5 }
    });
    await post('seller-earlier', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'], '+66811111125').expect(201);
  });

  it('counts a window across a month boundary once', async () => {
    const { post, setClock, subscription } = fixture({ start: '2026-12-20T00:00:00.000Z' });
    await post('seller-boundary', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111126').expect(201);
    setClock('2027-01-05T00:00:00.000Z');
    await post('seller-boundary', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111126').expect(201);
    expect(await subscription('seller-boundary', '+66811111126')).toMatchObject({
      usedPostsThisMonth: 4, remainingPostsThisMonth: 1, freeWelcome: { remainingPostUnits: 1 }
    });
    // A new month does not refill it.
    await post('seller-boundary', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111126').expect(402);
    await post('seller-boundary', ['TIKTOK'], '+66811111126').expect(201);
  });

  it('never spends add-on units for Basic and replays an accepted post', async () => {
    const { app } = fixture();
    const send = () => request(app).post('/posts').set('x-postdee-user-id', 'seller-replay')
      .set('x-postdee-phone-verified', 'true').set('x-postdee-phone-number', '+66811111127')
      .send({ clientRequestId: 'replay-request-1', caption: 'Replay', platforms: ['TIKTOK'],
        videoS3Key: ownedUploadKey('seller-replay', 'replay.mp4') });
    const created = await send().expect(201);
    const replayed = await send().expect(200);
    expect(replayed.body).toMatchObject({ idempotentReplay: true, post: { id: created.body.post.id } });
  });

  it('refuses to post when the grant cannot be checked', async () => {
    const { post } = fixture({ grants: { claim: async () => { throw new Error('database down'); } } });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const response = await post('seller-closed', ['TIKTOK'], '+66811111128').expect(503);
    expect(response.body).toEqual({ status: 'error', code: 'FREE_WELCOME_UNAVAILABLE',
      message: 'Free credits could not be checked. Please try again.' });
    errors.mockRestore();
  });

  it('leaves paid plans on their monthly allowance', async () => {
    const { post, subscription } = fixture();
    await post('seller-pro', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'], '+66811111129', 'PRO').expect(201);
    await post('seller-pro', ['TIKTOK', 'YOUTUBE_SHORTS'], '+66811111129', 'PRO').expect(201);
    expect(await subscription('seller-pro', '+66811111129', 'PRO')).toMatchObject({
      monthlyPostLimit: 250, usedPostsThisMonth: 6, remainingPostsThisMonth: 244,
      freeWelcome: { status: 'NOT_APPLICABLE' }
    });
  });
});

describe('free welcome grant and account deletion', () => {
  it('keeps the number used after the account is deleted', async () => {
    const grants = createInMemoryFreeWelcomeGrantStore();
    const { app, subscription, post } = fixture({ grants });
    await post('seller-deleted', ['TIKTOK'], '+66811111130').expect(201);
    await request(app).delete('/account').set('x-postdee-user-id', 'seller-deleted').expect(200);
    expect((await subscription('seller-returning', '+66811111130')).freeWelcome)
      .toMatchObject({ status: 'PHONE_ALREADY_USED', remainingPostUnits: 0 });
    await post('seller-returning', ['TIKTOK'], '+66811111130').expect(402);
  });
});
