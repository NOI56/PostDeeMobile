import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { PlatformSettings } from '../posts/platformSettings.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { createPostStore, type Platform } from '../posts/postStore.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { createReminderPostSettler, createReminderPublishing } from './reminderPublishing.js';
import { registerReminderRoutes } from './reminderRoutes.js';

// Reminder posts (2026-12-16): one push at the post's time, then the
// member's answer or a 7-day expiry. Refunds only when PostDee could not
// deliver the reminder.
const userId = 'seller-reminder';
const startedAt = Date.parse('2026-12-16T00:00:00.000Z');
const hour = 60 * 60 * 1000;
const dueAt = new Date(startedAt + hour).toISOString();

const setup = async ({
  plan = 'PRO' as SubscriptionPlan,
  accountLimit = 2,
  scheduled = true,
  setNumber = 1,
  runWithOwnerLifetime = (async (_owner, operation) => operation()) as RunWithActiveOwner,
  platformSettings = { INSTAGRAM_PERSONAL: { caption: 'Instagram words' } } as PlatformSettings
} = {}) => {
  let nowMs = startedAt;
  const now = () => new Date(nowMs);
  const socialStore = createInMemorySocialConnectionStore();
  const save = async (platform: 'INSTAGRAM_PERSONAL' | 'FACEBOOK_GROUP', displayName: string) => {
    const result = await socialStore.saveReminderConnection!({
      userId, platform, setNumber, displayName, mode: 'create'
    });
    if (result.status !== 'saved') throw new Error('not saved');
    return result.connection;
  };
  const instagram = await save('INSTAGRAM_PERSONAL', 'My IG');
  const facebook = await save('FACEBOOK_GROUP', 'Market group');
  const postStore = createPostStore();
  const publishStore = createInMemoryPlatformPublishStore({ claimReminderPost: postStore.claimReminderPost });
  const reminderStore = publishStore.reminder;
  const platforms: Platform[] = ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'];
  const post = await postStore.create({
    userId, caption: 'New stock', videoS3Key: `uploads/${userId}/clip/video.mp4`,
    platformVideoS3Keys: { FACEBOOK_GROUP: `uploads/${userId}/clip/video-fb.mp4` },
    platforms,
    platformSettings,
    platformTargets: { INSTAGRAM_PERSONAL: buildPlatformTarget(instagram), FACEBOOK_GROUP: buildPlatformTarget(facebook) },
    ...(scheduled ? { scheduledAt: dueAt } : {}),
    publishProvider: 'REMINDER'
  });
  await reminderStore.ensurePending({ postId: post.id, userId, platforms, dueAt: post.scheduledAt ?? now().toISOString() });
  const notify = vi.fn(async (_input: { userId: string; postId: string; platforms: readonly Platform[] }) => undefined);
  const onPostSettled = vi.fn(async (_postId: string) => undefined);
  const refund = vi.spyOn(postStore, 'refundProviderPlatform');
  const settlePost = createReminderPostSettler({ postStore, reminderStore, onPostSettled });
  const runner = createReminderPublishing({
    postStore, reminderStore, socialConnectionStore: socialStore, notify, settlePost,
    assertOwnerActive: async () => undefined,
    runWithOwnerLifetime,
    readOwnerPlan: async () => plan,
    readAccountSetLimit: async () => accountLimit,
    now
  });
  const app = express();
  app.use(express.json());
  registerReminderRoutes(app, (httpRequest, response, next) => {
    response.locals.authUser = { id: httpRequest.header('x-postdee-user-id') ?? userId, provider: 'mock' };
    next();
  }, {
    postStore, reminderStore, socialConnectionStore: socialStore, settlePost,
    createMediaDownloadUrl: async (key) => `https://files.test/${key}?signed=1`,
    now
  });
  const rowsOf = async () => Object.fromEntries((await reminderStore.listForPost(post.id)).map((row) => [row.platform, row]));
  const readPost = () => postStore.findOwned({ postId: post.id, userId });
  const answer = (platform: string, result: string, owner = userId) =>
    request(app).post(`/posts/${post.id}/reminders/${platform}/result`).set('x-postdee-user-id', owner).send({ result });
  return {
    app, post, postStore, publishStore, reminderStore, socialStore, runner, notify, onPostSettled, refund,
    rowsOf, readPost, answer, setNow: (ms: number) => { nowMs = ms; }
  };
};

describe('reminder publishing runner', () => {
  it('pushes once when the post is due and waits for the member', async () => {
    const { runner, notify, rowsOf, readPost, setNow, post } = await setup();
    await runner.runOnce();
    expect(notify).not.toHaveBeenCalled();
    expect((await readPost())?.status).toBe('QUEUED');

    setNow(startedAt + hour);
    await runner.runOnce();
    expect(notify).toHaveBeenCalledExactlyOnceWith({ userId, postId: post.id, platforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'] });
    expect((await readPost())?.status).toBe('PUBLISHING');
    const rows = await rowsOf();
    expect(rows.INSTAGRAM_PERSONAL).toMatchObject({
      status: 'PENDING', notifiedAt: dueAt, expiresAt: new Date(startedAt + hour + 7 * 24 * hour).toISOString(), refundable: false
    });

    setNow(startedAt + 2 * hour);
    await runner.runOnce();
    expect(notify).toHaveBeenCalledTimes(1);
  });

  it('pushes a post-now reminder post on the next poll', async () => {
    const { runner, notify } = await setup({ scheduled: false });
    await runner.runOnce();
    expect(notify).toHaveBeenCalledTimes(1);
  });

  it('settles on the member answers without refunding NOT_POSTED', async () => {
    const { runner, answer, setNow, readPost, onPostSettled, refund, publishStore, post } = await setup();
    setNow(startedAt + hour);
    await runner.runOnce();
    setNow(startedAt + 2 * hour);
    const posted = await answer('INSTAGRAM_PERSONAL', 'POSTED').expect(200);
    expect(posted.body).toMatchObject({ postStatus: 'PUBLISHING', reminder: { platform: 'INSTAGRAM_PERSONAL', state: 'POSTED' } });
    await answer('INSTAGRAM_PERSONAL', 'POSTED').expect(200);
    expect((await answer('INSTAGRAM_PERSONAL', 'NOT_POSTED').expect(409)).body.code).toBe('REMINDER_ALREADY_FINISHED');
    expect(onPostSettled).not.toHaveBeenCalled();
    const notPosted = await answer('FACEBOOK_GROUP', 'NOT_POSTED').expect(200);
    expect(notPosted.body).toMatchObject({ postStatus: 'PARTIAL_PUBLISHED', reminder: { state: 'NOT_POSTED' } });
    const settled = await readPost();
    expect(settled).toMatchObject({ status: 'PARTIAL_PUBLISHED', publishedAt: new Date(startedAt + 2 * hour).toISOString() });
    expect(settled?.refundedPlatforms).toBeUndefined();
    expect(refund).not.toHaveBeenCalled();
    expect(onPostSettled).toHaveBeenCalledExactlyOnceWith(post.id);
    const records = await publishStore.listForPostIds([post.id]);
    expect(records.find((record) => record.platform === 'INSTAGRAM_PERSONAL')).toMatchObject({
      status: 'PUBLISHED', deliveryOutcome: 'LIVE', reminder: { result: 'POSTED' }
    });
    expect(records.find((record) => record.platform === 'FACEBOOK_GROUP')).toMatchObject({
      status: 'FAILED', errorMessage: 'REMINDER_NOT_POSTED', reminder: { result: 'NOT_POSTED' }
    });
  });

  it('expires an unanswered reminder after 7 days without a refund', async () => {
    const { runner, setNow, readPost, refund, rowsOf, notify } = await setup();
    setNow(startedAt + hour);
    await runner.runOnce();
    setNow(startedAt + hour + 7 * 24 * hour - 1);
    await runner.runOnce();
    expect((await rowsOf()).INSTAGRAM_PERSONAL?.status).toBe('PENDING');
    setNow(startedAt + hour + 7 * 24 * hour);
    await runner.runOnce();
    const rows = await rowsOf();
    expect(rows.INSTAGRAM_PERSONAL).toMatchObject({ status: 'FAILED', result: 'EXPIRED', refundable: false });
    expect(rows.INSTAGRAM_PERSONAL?.confirmedAt).toBeUndefined();
    expect((await readPost())?.status).toBe('FAILED');
    expect(refund).not.toHaveBeenCalled();
    expect(notify).toHaveBeenCalledTimes(1);
  });

  it('fails a removed reminder channel refundable, without a push', async () => {
    const { runner, setNow, readPost, socialStore, notify, rowsOf } = await setup({ plan: 'STARTER' });
    await socialStore.disconnect({ userId, platform: 'INSTAGRAM_PERSONAL' });
    setNow(startedAt + hour);
    await runner.runOnce();
    const rows = await rowsOf();
    expect(rows.INSTAGRAM_PERSONAL).toMatchObject({ status: 'FAILED', refundable: true });
    expect(rows.FACEBOOK_GROUP).toMatchObject({ status: 'PENDING', notifiedAt: dueAt });
    expect(notify).toHaveBeenCalledExactlyOnceWith(expect.objectContaining({ platforms: ['FACEBOOK_GROUP'] }));
    expect((await readPost())?.refundedPlatforms).toBeUndefined();
    await socialStore.disconnect({ userId, platform: 'FACEBOOK_GROUP' });
  });

  it('refunds every platform when no reminder could be delivered', async () => {
    const { runner, setNow, readPost, socialStore, notify, publishStore, post, onPostSettled } = await setup({ plan: 'STARTER' });
    await socialStore.disconnect({ userId, platform: 'INSTAGRAM_PERSONAL' });
    await socialStore.disconnect({ userId, platform: 'FACEBOOK_GROUP' });
    setNow(startedAt + hour);
    await runner.runOnce();
    expect(notify).not.toHaveBeenCalled();
    const settled = await readPost();
    expect(settled?.status).toBe('FAILED');
    expect(settled?.refundedPlatforms).toEqual(['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP']);
    expect((await publishStore.listForPostIds([post.id])).map((record) => record.errorMessage))
      .toEqual(['REMINDER_CHANNEL_REMOVED', 'REMINDER_CHANNEL_REMOVED']);
    expect(onPostSettled).toHaveBeenCalledOnce();
  });

  it('fails a reminder in a locked set refundable', async () => {
    const { runner, setNow, readPost, notify, publishStore, post } = await setup({ setNumber: 2, accountLimit: 1 });
    setNow(startedAt + hour);
    await runner.runOnce();
    expect(notify).not.toHaveBeenCalled();
    expect((await readPost())?.refundedPlatforms).toEqual(['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP']);
    expect((await publishStore.listForPostIds([post.id]))[0]?.errorMessage).toBe('SOCIAL_ACCOUNT_LOCKED');
  });

  it('fails a scheduled reminder refundable once the paid plan ended', async () => {
    const { runner, setNow, readPost, notify, publishStore, post } = await setup({ plan: 'BASIC' });
    setNow(startedAt + hour);
    await runner.runOnce();
    expect(notify).not.toHaveBeenCalled();
    expect((await readPost())).toMatchObject({ status: 'FAILED', refundedPlatforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'] });
    expect((await publishStore.listForPostIds([post.id]))[0]?.errorMessage).toBe('PAID_PLAN_REQUIRED');
  });

  it('fails refundable when the owner cannot be served', async () => {
    const { runner, setNow, readPost, notify, publishStore, post } = await setup({
      runWithOwnerLifetime: async () => { throw new UploadSessionConflictError('ACCOUNT_DELETION_IN_PROGRESS', 'deleting'); }
    });
    setNow(startedAt + hour);
    await runner.runOnce();
    expect(notify).not.toHaveBeenCalled();
    expect((await readPost())?.status).toBe('FAILED');
    expect((await publishStore.listForPostIds([post.id]))[0]?.errorMessage).toBe('REMINDER_NOT_SENT');
  });

  it('claims nothing for a post that moved to another time meanwhile', async () => {
    const { reminderStore, readPost, post } = await setup();
    expect(await reminderStore.markNotified({
      postId: post.id, userId, expectedScheduledAt: new Date(startedAt + 3 * hour).toISOString(),
      now: new Date(startedAt + 3 * hour).toISOString(), expiresAt: new Date(startedAt + 9 * hour).toISOString()
    })).toEqual([]);
    expect(await reminderStore.markNotified({
      postId: post.id, userId, expectedScheduledAt: dueAt,
      now: new Date(startedAt + hour - 1).toISOString(), expiresAt: new Date(startedAt + 9 * hour).toISOString()
    })).toEqual([]);
    expect((await readPost())?.status).toBe('QUEUED');
  });

  it('keeps reminder rows away from the posting workers', async () => {
    const { runner, setNow, publishStore, postStore, post } = await setup({ scheduled: false });
    const far = '2027-01-01T00:00:00.000Z';
    const provider = publishStore.provider;
    const expectNoProviderRows = async () => {
      expect(await provider.listOutbox({ now: far, limit: 50 })).toEqual([]);
      expect(await provider.listOverdueOutbox({ dueBefore: far, limit: 50 })).toEqual([]);
      expect(await provider.listResultChecks({ now: far, limit: 50 })).toEqual([]);
      expect(await provider.listTikTokOutbox({ now: far, limit: 50 })).toEqual([]);
      expect(await provider.listGuardOwners({ now: far, dueBefore: far, limit: 50 })).toEqual([]);
      expect(await provider.listOwnerWaitingRows({ userId })).toEqual([]);
      expect(await provider.listForPost(post.id)).toEqual([]);
      expect(await publishStore.inProcess.listDueChecks({ now: far, limit: 50 })).toEqual([]);
    };
    await expectNoProviderRows();
    expect(await postStore.listDue({ now: far })).toEqual([]);
    expect(await postStore.claimForPublish({ postId: post.id, expectedRunAt: far })).toBe(false);
    expect(await provider.complete({
      postId: post.id, platform: 'INSTAGRAM_PERSONAL', expectedProviderPostId: null,
      outcome: { status: 'FAILED', errorMessage: 'x' }
    })).toBe(false);
    setNow(startedAt);
    await runner.runOnce();
    await expectNoProviderRows();
    // Startup recovery never takes a waiting reminder post.
    expect(await postStore.listPublishing()).toEqual([]);
  });
});

describe('reminder member routes', () => {
  it('lists what the member needs to post by hand', async () => {
    const { app, post, runner, setNow } = await setup();
    const before = await request(app).get(`/posts/${post.id}/reminders`).expect(200);
    expect(before.headers['cache-control']).toBe('private, no-store');
    expect(before.body).toMatchObject({ status: 'ok', postId: post.id, postStatus: 'QUEUED' });
    expect(before.body.reminders).toEqual([
      {
        platform: 'INSTAGRAM_PERSONAL', displayName: 'My IG', accountKind: 'PERSONAL', caption: 'Instagram words',
        videoDownloadUrl: `https://files.test/uploads/${userId}/clip/video.mp4?signed=1`, state: 'WAITING'
      },
      {
        platform: 'FACEBOOK_GROUP', displayName: 'Market group', accountKind: 'GROUP', caption: 'New stock',
        videoDownloadUrl: `https://files.test/uploads/${userId}/clip/video-fb.mp4?signed=1`, state: 'WAITING'
      }
    ]);
    expect(JSON.stringify(before.body)).not.toContain('reminder:');
    setNow(startedAt + hour);
    await runner.runOnce();
    const due = await request(app).get(`/posts/${post.id}/reminders`).expect(200);
    expect(due.body.reminders[0]).toMatchObject({ state: 'DUE', notifiedAt: dueAt });
    expect(due.body.reminders[0].expiresAt).toBe(new Date(startedAt + hour + 7 * 24 * hour).toISOString());
  });

  // First comment and note to self (2026-12-17): shown per channel, only
  // when that channel's settings hold them.
  it('adds the first comment and note to self of each channel that has them', async () => {
    const { app, post, answer, runner, setNow } = await setup({ platformSettings: {
      INSTAGRAM_PERSONAL: { caption: 'Instagram words', firstComment: 'Price 99, DM us', note: 'Use song A' },
      FACEBOOK_GROUP: { note: 'Pin the post' }
    } });
    const listed = await request(app).get(`/posts/${post.id}/reminders`).expect(200);
    expect(listed.body.reminders).toEqual([
      expect.objectContaining({
        platform: 'INSTAGRAM_PERSONAL', caption: 'Instagram words', firstComment: 'Price 99, DM us', note: 'Use song A'
      }),
      expect.objectContaining({ platform: 'FACEBOOK_GROUP', caption: 'New stock', note: 'Pin the post' })
    ]);
    expect(listed.body.reminders[1]).not.toHaveProperty('firstComment');
    setNow(startedAt + hour);
    await runner.runOnce();
    const posted = await answer('INSTAGRAM_PERSONAL', 'POSTED').expect(200);
    expect(posted.body.reminder).toMatchObject({ firstComment: 'Price 99, DM us', note: 'Use song A', state: 'POSTED' });
  });

  it('refuses an answer before the push, a wrong platform or result, and another owner', async () => {
    const { app, post, answer } = await setup();
    expect((await answer('INSTAGRAM_PERSONAL', 'POSTED').expect(409)).body.code).toBe('REMINDER_NOT_DUE');
    expect((await answer('TIKTOK', 'POSTED').expect(400)).body.code).toBe('REMINDER_CHANNEL_PLATFORM_UNSUPPORTED');
    expect((await answer('INSTAGRAM_REELS', 'POSTED').expect(400)).body.code).toBe('REMINDER_CHANNEL_PLATFORM_UNSUPPORTED');
    expect((await answer('INSTAGRAM_PERSONAL', 'MAYBE').expect(400)).body.code).toBe('REMINDER_RESULT_INVALID');
    expect((await answer('INSTAGRAM_PERSONAL', 'POSTED', 'someone-else').expect(404)).body.code).toBe('REMINDER_POST_NOT_FOUND');
    await request(app).get(`/posts/${post.id}/reminders`).set('x-postdee-user-id', 'someone-else').expect(404);
  });

  it('answers 404 for a post that is not a reminder post', async () => {
    const { app, postStore } = await setup();
    const automatic = await postStore.create({
      userId, caption: 'x', videoS3Key: `uploads/${userId}/clip/other.mp4`, platforms: ['TIKTOK'], publishProvider: 'POSTPROXY'
    });
    await request(app).get(`/posts/${automatic.id}/reminders`).expect(404);
  });
});
