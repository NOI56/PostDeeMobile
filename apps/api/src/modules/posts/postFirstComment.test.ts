import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { ReadMemberPostPublishing } from '../socialConnections/memberPostingProvider.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import type { ResolveCurrentPlatformTarget } from './platformTargets.js';
import { createPostStore, type PostPublishProvider } from './postStore.js';
import { registerPostRoutes } from './postRoutes.js';

// Automatic first comment (2026-12-17): only PostProxy posts the first
// comment of an Instagram professional or Facebook Page Reel. A post that
// would go through another provider is refused before anything is stored or
// counted, never sent without its comment.
describe('POST /posts with an automatic first comment', () => {
  const userId = 'seller-comment';
  const videoS3Key = `uploads/${userId}/clip/video.mp4`;

  const createFixture = ({ publishProvider, readMemberPublishing }: {
    publishProvider?: PostPublishProvider;
    readMemberPublishing?: ReadMemberPostPublishing;
  } = {}) => {
    const resolvePlatformTarget: ResolveCurrentPlatformTarget = vi.fn(async ({ platform }) => ({
      accountId: `${platform}-account`, connectedAt: '2026-12-01T00:00:00.000Z'
    }));
    const store = createPostStore();
    const createWithinMonthlyLimit = vi.spyOn(store, 'createWithinMonthlyLimit');
    const subscriptionStore = createSubscriptionStore();
    subscriptionStore.getPlan = async () => 'PRO';
    const app = express();
    const router = express.Router();
    app.use(express.json());
    registerPostRoutes(
      router, store, createInMemoryPublishQueue(),
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
        next();
      },
      createUserStore(), subscriptionStore, createInMemoryPlatformPublishStore(),
      {
        now: () => new Date('2026-12-17T00:00:00.000Z'),
        resolvePlatformTarget,
        ...(publishProvider ? { publishProvider } : {}),
        ...(readMemberPublishing ? { readMemberPublishing } : {})
      }
    );
    app.use(router);
    return { app, store, createWithinMonthlyLimit, resolvePlatformTarget };
  };

  const send = (app: express.Express, platformSettings: Record<string, unknown>) =>
    request(app).post('/posts').send({
      caption: 'New stock today', videoS3Key, platforms: Object.keys(platformSettings), platformSettings
    });

  const withComment = {
    INSTAGRAM_REELS: { shareToFeed: true, firstComment: 'Price 99, DM us' },
    FACEBOOK_REELS: { publishMode: 'PUBLISH', firstComment: 'Link in bio' }
  };

  const expectRefused = async (
    fixture: ReturnType<typeof createFixture>,
    platformSettings: Record<string, unknown>
  ) => {
    const response = await send(fixture.app, platformSettings).expect(409);
    expect(response.body).toEqual({
      status: 'error',
      code: 'FIRST_COMMENT_NOT_AVAILABLE',
      message: 'Automatic first comments are not available for this account yet. Remove the first comment and try again.'
    });
    expect(fixture.createWithinMonthlyLimit).not.toHaveBeenCalled();
    await expect(fixture.store.list({ userId })).resolves.toEqual([]);
  };

  it('stores it for a post PostProxy publishes', async () => {
    const fixture = createFixture({ publishProvider: 'POSTPROXY' });
    const response = await send(fixture.app, withComment).expect(201);
    expect(response.body.post.platformSettings).toEqual(withComment);
    const [stored] = await fixture.store.list({ userId });
    expect(stored).toMatchObject({ publishProvider: 'POSTPROXY', platformSettings: withComment });
  });

  it.each([
    ['Instagram', { INSTAGRAM_REELS: withComment.INSTAGRAM_REELS }],
    ['Facebook', { FACEBOOK_REELS: withComment.FACEBOOK_REELS }],
    ['Facebook beside an Instagram Reel without one', {
      INSTAGRAM_REELS: { shareToFeed: true }, FACEBOOK_REELS: withComment.FACEBOOK_REELS
    }]
  ])('refuses %s with PostPeer publishing, before the account lookup', async (_name, platformSettings) => {
    const fixture = createFixture();
    await expectRefused(fixture, platformSettings);
    expect(fixture.resolvePlatformTarget).not.toHaveBeenCalled();
  });

  it('refuses it for a member who posts through PostPeer, and stores it for one on PostProxy', async () => {
    const onPostPeer = createFixture({
      publishProvider: 'POSTPROXY',
      readMemberPublishing: async () => ({
        provider: 'POSTPEER', resolvePlatformTarget: async ({ platform }) => ({
          accountId: `${platform}-postpeer`, connectedAt: '2026-12-01T00:00:00.000Z'
        })
      })
    });
    await expectRefused(onPostPeer, withComment);

    const onPostProxy = createFixture({
      publishProvider: 'POSTPROXY',
      readMemberPublishing: async () => ({
        provider: 'POSTPROXY', publishProvider: 'POSTPROXY', resolvePlatformTarget: async ({ platform }) => ({
          accountId: `${platform}-postproxy`, connectedAt: '2026-12-01T00:00:00.000Z'
        })
      })
    });
    await send(onPostProxy.app, withComment).expect(201);
    await expect(onPostProxy.store.list({ userId })).resolves.toEqual([
      expect.objectContaining({ publishProvider: 'POSTPROXY', platformSettings: withComment })
    ]);
  });

  it('keeps posting without a first comment through PostPeer as before', async () => {
    const fixture = createFixture();
    const platformSettings = { INSTAGRAM_REELS: { shareToFeed: true, firstComment: '   ' } };
    const response = await send(fixture.app, platformSettings).expect(201);
    expect(response.body.post.platformSettings).toEqual({ INSTAGRAM_REELS: { shareToFeed: true } });
  });

  it('refuses a first comment over 2196 UTF-16 units as invalid settings', async () => {
    const fixture = createFixture({ publishProvider: 'POSTPROXY' });
    const response = await send(fixture.app, {
      INSTAGRAM_REELS: { shareToFeed: true, firstComment: 'x'.repeat(2197) }
    }).expect(400);
    expect(response.body.code).toBe('INVALID_PLATFORM_SETTINGS');
    expect(fixture.createWithinMonthlyLimit).not.toHaveBeenCalled();
  });
});
