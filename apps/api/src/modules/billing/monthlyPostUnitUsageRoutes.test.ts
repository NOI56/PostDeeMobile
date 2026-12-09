// GET /billing/subscription post usage (2026-12-10): a unit returned in a
// later month counts in that month, and welcome-grant posts never count
// against a paid month.
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { createPostStore } from '../posts/postStore.js';

const ownedUploadKey = (userId: string, fileName: string) =>
  'uploads/' + encodeURIComponent(userId) + '/clip/' + fileName;

afterEach(() => { vi.useRealTimers(); });

describe('post usage on GET /billing/subscription', () => {
  it('shows a Starter member the whole first month after using the welcome credits', async () => {
    let now = new Date('2026-12-03T09:00:00.000Z');
    const app = createApp({ now: () => now });
    const userId = 'seller-welcome-then-starter';
    const subscription = async () => (await request(app).get('/billing/subscription')
      .set('x-postdee-user-id', userId).set('x-postdee-phone-verified', 'true').expect(200)).body.subscription;
    const post = (index: number) => request(app).post('/posts')
      .set('x-postdee-user-id', userId).set('x-postdee-phone-verified', 'true')
      .send({ caption: `Post ${index}`, videoS3Key: ownedUploadKey(userId, `video-${index}.mp4`), platforms: ['TIKTOK'] });

    for (let index = 1; index <= 5; index += 1) await post(index).expect(201);
    expect(await subscription()).toMatchObject({ plan: 'BASIC', usedPostsThisMonth: 5, remainingPostsThisMonth: 0 });

    now = new Date('2026-12-04T09:00:00.000Z');
    await request(app).post('/billing/mock-success').set('x-postdee-user-id', userId).send({ plan: 'STARTER' }).expect(200);
    expect(await subscription()).toMatchObject({ plan: 'STARTER', monthlyPostLimit: 120, usedPostsThisMonth: 0,
      remainingPostsThisMonth: 120 });
    await post(6).expect(201);
    expect(await subscription()).toMatchObject({ usedPostsThisMonth: 1, remainingPostsThisMonth: 119 });

    now = new Date('2027-01-04T09:00:00.000Z');
    expect(await subscription()).toMatchObject({ usedPostsThisMonth: 0, remainingPostsThisMonth: 120 });
  });

  it('counts a unit returned in December for a November post in December', async () => {
    let now = new Date('2026-11-28T10:00:00.000Z');
    const postStore = createPostStore();
    const app = createApp({ now: () => now, postStore });
    const userId = 'seller-returned-unit';
    await request(app).post('/billing/mock-success').set('x-postdee-user-id', userId).send({ plan: 'STARTER' }).expect(200);
    const november = await postStore.createWithinMonthlyLimit({ userId, caption: 'Scheduled for December',
      videoS3Key: ownedUploadKey(userId, 'november.mp4'), platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      scheduledAt: '2026-12-03T09:00:00.000Z', monthlyPostUnitLimit: 120, now: now.toISOString() });
    if (!november.ok) throw new Error('Expected a post');
    await postStore.createWithinMonthlyLimit({ userId, caption: 'December', videoS3Key: ownedUploadKey(userId, 'december.mp4'),
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], monthlyPostUnitLimit: 120, now: '2026-12-02T10:00:00.000Z' });

    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-03T09:05:00.000Z'));
    await expect(postStore.refundProviderPlatform!({ postId: november.post.id, userId, platform: 'TIKTOK' })).resolves.toBe(true);
    vi.useRealTimers();

    now = new Date('2026-12-05T00:00:00.000Z');
    expect((await request(app).get('/billing/subscription').set('x-postdee-user-id', userId).expect(200)).body.subscription)
      .toMatchObject({ plan: 'STARTER', usedPostsThisMonth: 2, remainingPostsThisMonth: 118 });
  });
});
