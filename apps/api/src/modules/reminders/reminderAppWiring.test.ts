import request from 'supertest';
import { describe, expect, it } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import type { ReminderPublishing } from './reminderPublishing.js';

// The whole path through createApp with the memory stores: REMINDER_CHANNELS
// gates new reminder channels and posts, and the scheduler's reminder runner
// is built either way.
const reminderHeader = { 'X-PostDee-Platforms': 'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP' };

describe('reminder channels in the app', () => {
  it('stays off by default but keeps the runner for reminders already scheduled', async () => {
    const app = createApp({ config: readServerConfig({}) });
    const listed = await request(app).get('/social-connections')
      .set('x-postdee-user-id', 'seller-off').set(reminderHeader).expect(200);
    expect(listed.body.reminderChannelsEnabled).toBe(false);
    const refused = await request(app).post('/social-connections/INSTAGRAM_PERSONAL/reminder')
      .set('x-postdee-user-id', 'seller-off').set(reminderHeader).send({ displayName: 'Mine' }).expect(409);
    expect(refused.body.code).toBe('REMINDER_CHANNELS_DISABLED');
    expect(app.locals.reminderPublishing).toBeDefined();
  });

  it('saves a reminder channel, takes a post to it and pushes the reminder when it is due', async () => {
    const app = createApp({ config: readServerConfig({ REMINDER_CHANNELS: 'on' }) });
    const seller = 'seller-on';
    await request(app).post('/social-connections/INSTAGRAM_PERSONAL/reminder')
      .set('x-postdee-user-id', seller).set(reminderHeader)
      .send({ displayName: 'Mine' }).expect(201);
    const created = await request(app).post('/posts').set('x-postdee-user-id', seller).set(reminderHeader).send({
      caption: 'New stock', videoS3Key: `uploads/${seller}/clip/video.mp4`, platforms: ['INSTAGRAM_PERSONAL'],
      subscriptionPlan: 'PRO'
    });
    expect(created.status).toBe(201);
    expect(created.body.post).toMatchObject({ deliveryMode: 'REMINDER', status: 'QUEUED' });
    await (app.locals.reminderPublishing as ReminderPublishing).runOnce();
    const reminders = await request(app).get(`/posts/${created.body.post.id}/reminders`)
      .set('x-postdee-user-id', seller).expect(200);
    expect(reminders.body).toMatchObject({ postStatus: 'PUBLISHING', reminders: [{ platform: 'INSTAGRAM_PERSONAL', state: 'DUE' }] });
    await request(app).post(`/posts/${created.body.post.id}/reminders/INSTAGRAM_PERSONAL/result`)
      .set('x-postdee-user-id', seller).send({ result: 'POSTED' }).expect(200);
    const detail = await request(app).get(`/posts/${created.body.post.id}`).set('x-postdee-user-id', seller).expect(200);
    expect(detail.body.post).toMatchObject({ status: 'PUBLISHED', deliveryMode: 'REMINDER' });
    expect(detail.body.post.platformResults[0]).toMatchObject({
      platform: 'INSTAGRAM_PERSONAL', status: 'PUBLISHED', deliveryMode: 'REMINDER', memberAction: 'POSTED'
    });
  });

  it('takes a Facebook profile and group as one reminder post with two rows', async () => {
    const app = createApp({ config: readServerConfig({ REMINDER_CHANNELS: 'on' }) });
    const seller = 'seller-facebook';
    for (const platform of ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP']) {
      await request(app).post(`/social-connections/${platform}/reminder`)
        .set('x-postdee-user-id', seller).set(reminderHeader).send({ displayName: platform }).expect(201);
    }
    const created = await request(app).post('/posts').set('x-postdee-user-id', seller).set(reminderHeader).send({
      caption: 'New stock', videoS3Key: `uploads/${seller}/clip/video.mp4`, platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'],
      subscriptionPlan: 'PRO'
    }).expect(201);
    await (app.locals.reminderPublishing as ReminderPublishing).runOnce();
    const reminders = await request(app).get(`/posts/${created.body.post.id}/reminders`)
      .set('x-postdee-user-id', seller).expect(200);
    expect(reminders.body.reminders).toEqual([
      expect.objectContaining({ platform: 'FACEBOOK_PROFILE', accountKind: 'PROFILE', state: 'DUE' }),
      expect.objectContaining({ platform: 'FACEBOOK_GROUP', accountKind: 'GROUP', state: 'DUE' })
    ]);
  });
});
