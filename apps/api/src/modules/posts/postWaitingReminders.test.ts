import request from 'supertest';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import type { ReminderPublishing } from '../reminders/reminderPublishing.js';

// Home reads only its newest posts, so a reminder post made before them was
// missing from its "waiting for you to post" card although it was already
// waiting. `waitingReminders=true` adds those posts to the same answer.
describe('GET /posts?waitingReminders=true', () => {
  const seller = 'seller-waiting';
  const reminderHeader = { 'X-PostDee-Platforms': 'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP' };
  const startedAt = Date.parse('2026-12-23T08:00:00.000Z');

  beforeEach(() => vi.useFakeTimers({ toFake: ['Date'], now: startedAt }));
  afterEach(() => vi.useRealTimers());

  const later = (minutes: number) => new Date(startedAt + minutes * 60_000).toISOString();

  const fixture = async () => {
    const app = createApp({ config: readServerConfig({ REMINDER_CHANNELS: 'on' }) });
    const connect = (userId: string) => request(app).post('/social-connections/INSTAGRAM_PERSONAL/reminder')
      .set('x-postdee-user-id', userId).set(reminderHeader).send({ displayName: 'Mine' }).expect(201);
    await connect(seller);
    let file = 0;
    // Each post is made a second after the one before it.
    const post = async (caption: string, { userId = seller, scheduledAt }: { userId?: string; scheduledAt?: string } = {}) => {
      vi.setSystemTime(Date.now() + 1000);
      const created = await request(app).post('/posts').set('x-postdee-user-id', userId).set(reminderHeader).send({
        caption, videoS3Key: `uploads/${userId}/clip/video-${(file += 1)}.mp4`, platforms: ['INSTAGRAM_PERSONAL'],
        subscriptionPlan: 'PRO', ...(scheduledAt ? { scheduledAt } : {})
      }).expect(201);
      return created.body.post.id as string;
    };
    const push = () => (app.locals.reminderPublishing as ReminderPublishing).runOnce();
    const read = async (query: string, userId = seller) =>
      (await request(app).get(`/posts?${query}`).set('x-postdee-user-id', userId).expect(200)).body as {
        posts: Array<{ id: string; caption: string }>;
        waitingReminderPosts?: Array<{ id: string; caption: string; platformResults: Array<{ memberAction?: string }> }>;
      };
    return { app, connect, post, push, read };
  };
  const captions = (posts: Array<{ caption: string }> | undefined) => posts?.map((post) => post.caption);

  it('adds the posts that wait for the member, however many newer posts exist', async () => {
    const { post, push, read } = await fixture();
    await post('first reminder');
    await post('second reminder');
    await push();
    for (const caption of ['newer 1', 'newer 2', 'newer 3']) await post(caption, { scheduledAt: later(600) });

    const answer = await read('includeMedia=true&limit=3&waitingReminders=true');

    // The newest list itself keeps its rule and its limit.
    expect(captions(answer.posts)).toEqual(['newer 3', 'newer 2', 'newer 1']);
    expect(captions(answer.waitingReminderPosts)).toEqual(['second reminder', 'first reminder']);
    expect(answer.waitingReminderPosts![0]!.platformResults).toEqual([
      expect.objectContaining({ platform: 'INSTAGRAM_PERSONAL', deliveryMode: 'REMINDER', memberAction: 'DUE' })
    ]);
  });

  it('answers a waiting post in the shape of the same post in the list', async () => {
    const { post, push, read } = await fixture();
    const id = await post('waiting');
    await push();
    const answer = await read('includeMedia=true&limit=3&waitingReminders=true');
    expect(answer.waitingReminderPosts).toEqual(answer.posts.filter((candidate) => candidate.id === id));
    expect(answer.waitingReminderPosts).toHaveLength(1);
  });

  it('leaves out reminders not sent yet, answered ones and other members\' posts', async () => {
    const { app, connect, post, push, read } = await fixture();
    const answered = await post('answered');
    await connect('someone-else');
    await post('not mine', { userId: 'someone-else' });
    await post('later', { scheduledAt: later(600) });
    await push();
    await request(app).post(`/posts/${answered}/reminders/INSTAGRAM_PERSONAL/result`)
      .set('x-postdee-user-id', seller).send({ result: 'POSTED' }).expect(200);

    expect((await read('limit=15&waitingReminders=true')).waitingReminderPosts).toEqual([]);
    expect(captions((await read('limit=15&waitingReminders=true', 'someone-else')).waitingReminderPosts)).toEqual(['not mine']);
  });

  it('changes nothing for an app that does not ask', async () => {
    const { post, push, read } = await fixture();
    await post('waiting');
    await push();
    for (const query of ['includeMedia=true&limit=3', 'limit=3&waitingReminders=1', '']) {
      const answer = await read(query);
      expect(answer).not.toHaveProperty('waitingReminderPosts');
      expect(captions(answer.posts)).toEqual(['waiting']);
    }
  });

  it.each(['waitingReminders=true', 'scheduled=true&limit=5&waitingReminders=true',
    'scheduled=true&upcoming=true&waitingReminders=true', 'pageSize=5&waitingReminders=true'
  ])('is only for the newest-posts read, not %s', async (query) => {
    const { post, push, read } = await fixture();
    await post('waiting');
    await push();
    expect(await read(query)).not.toHaveProperty('waitingReminderPosts');
  });
});
