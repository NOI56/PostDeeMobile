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
import { buildPostProxyTikTokCreatorInfo, buildTikTokConnectionRevision } from './tikTokDirectSettings.js';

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

// Round 3 (2026-12-17): TikTok Direct Posts, YouTube Shorts and Threads posts
// take the same first comment through PostProxy, within each platform's limit
// and choices. PostDee's own TikTok runner posts none either.
describe('POST /posts with an automatic first comment on TikTok, YouTube and Threads', () => {
  const userId = 'seller-comment-r3';
  const videoS3Key = `uploads/${userId}/clip/video.mp4`;
  const connectedAt = '2026-12-01T00:00:00.000Z';

  const createFixture = ({ publishProvider, tikTokDirectDelivery, tikTokAccountId = 'TIKTOK-account' }: {
    publishProvider?: PostPublishProvider;
    tikTokDirectDelivery?: boolean;
    tikTokAccountId?: string;
  } = {}) => {
    const resolvePlatformTarget: ResolveCurrentPlatformTarget = vi.fn(async ({ platform }) => ({
      accountId: platform === 'TIKTOK' ? tikTokAccountId : `${platform}-account`, connectedAt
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
        tikTokDirectPostEnabled: true,
        resolveTikTokCreatorInfo: async () => buildPostProxyTikTokCreatorInfo('Seller'),
        ...(publishProvider ? { publishProvider } : {}),
        ...(tikTokDirectDelivery ? { tikTokDirectDelivery } : {})
      }
    );
    app.use(router);
    return { app, store, createWithinMonthlyLimit, resolvePlatformTarget };
  };

  const tikTokDirectPost = (tikTokAccountId = 'TIKTOK-account') => ({
    publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE',
    disableComment: false, disableDuet: false, disableStitch: false,
    brandContentToggle: false, brandOrganicToggle: false, isAigc: false,
    videoDurationSeconds: 10, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
    creatorInfoRevision: buildTikTokConnectionRevision({ userId, target: { accountId: tikTokAccountId, connectedAt } })
  });
  const youtube = { title: 'New stock', visibility: 'public', madeForKids: false, containsSyntheticMedia: false };

  const send = (app: express.Express, platformSettings: Record<string, unknown>) =>
    request(app).post('/posts').send({
      caption: 'New stock today', videoS3Key, platforms: Object.keys(platformSettings), platformSettings
    });

  const expectNothingStored = async (fixture: ReturnType<typeof createFixture>) => {
    expect(fixture.createWithinMonthlyLimit).not.toHaveBeenCalled();
    await expect(fixture.store.list({ userId })).resolves.toEqual([]);
  };

  it('stores it for a post PostProxy publishes', async () => {
    const fixture = createFixture({ publishProvider: 'POSTPROXY' });
    const withComment = {
      TIKTOK: { ...tikTokDirectPost(), firstComment: 'Price 99' },
      YOUTUBE_SHORTS: { ...youtube, firstComment: ' Link in bio ' },
      THREADS: { topicTag: 'deals', firstComment: 'Shop link' }
    };
    const response = await send(fixture.app, withComment).expect(201);
    const stored = { ...withComment, YOUTUBE_SHORTS: { ...youtube, firstComment: 'Link in bio' } };
    expect(response.body.post.platformSettings).toEqual(stored);
    await expect(fixture.store.list({ userId })).resolves.toEqual([
      expect.objectContaining({ publishProvider: 'POSTPROXY', platformSettings: stored })
    ]);
  });

  it.each([
    ['TikTok', { TIKTOK: { ...tikTokDirectPost(), firstComment: 'Price 99' } }],
    ['YouTube', { YOUTUBE_SHORTS: { ...youtube, firstComment: 'Link in bio' } }]
  ])('refuses %s with PostPeer publishing, before the account lookup', async (_name, platformSettings) => {
    const fixture = createFixture();
    const response = await send(fixture.app, platformSettings).expect(409);
    expect(response.body.code).toBe('FIRST_COMMENT_NOT_AVAILABLE');
    expect(fixture.resolvePlatformTarget).not.toHaveBeenCalled();
    await expectNothingStored(fixture);
  });

  it('refuses a TikTok first comment that PostDee\'s own TikTok runner would deliver', async () => {
    const direct = { publishProvider: 'POSTPROXY' as const, tikTokDirectDelivery: true, tikTokAccountId: 'tiktok:open-1' };
    const refusedFixture = createFixture(direct);
    const refused = await send(refusedFixture.app, {
      TIKTOK: { ...tikTokDirectPost('tiktok:open-1'), firstComment: 'Price 99' }
    }).expect(409);
    expect(refused.body.code).toBe('FIRST_COMMENT_NOT_AVAILABLE');
    await expectNothingStored(refusedFixture);

    // PostProxy still posts the YouTube one beside a direct TikTok row.
    const besideFixture = createFixture(direct);
    await send(besideFixture.app, {
      TIKTOK: tikTokDirectPost('tiktok:open-1'), YOUTUBE_SHORTS: { ...youtube, firstComment: 'Link in bio' }
    }).expect(201);
    expect(besideFixture.createWithinMonthlyLimit).toHaveBeenCalledWith(expect.objectContaining({
      tikTokDirectDelivery: true,
      platformSettings: expect.objectContaining({ YOUTUBE_SHORTS: { ...youtube, firstComment: 'Link in bio' } })
    }));

    // A TikTok account saved through PostProxy is still PostProxy's.
    const postProxyFixture = createFixture({ publishProvider: 'POSTPROXY', tikTokDirectDelivery: true });
    await send(postProxyFixture.app, { TIKTOK: { ...tikTokDirectPost(), firstComment: 'Price 99' } }).expect(201);
  });

  it.each([
    ['a TikTok one over 150 UTF-16 units', { TIKTOK: { ...tikTokDirectPost(), firstComment: 'x'.repeat(151) } }],
    ['a TikTok one on an inbox draft', { TIKTOK: { publishMode: 'INBOX_DRAFT', firstComment: 'Price 99' } }],
    ['a TikTok one with comments off', { TIKTOK: { ...tikTokDirectPost(), disableComment: true, firstComment: 'Price 99' } }],
    ['a TikTok one on an Only me post', { TIKTOK: { ...tikTokDirectPost(), privacyLevel: 'SELF_ONLY', firstComment: 'Price 99' } }],
    ['a YouTube one over 2196 UTF-16 units', { YOUTUBE_SHORTS: { ...youtube, firstComment: 'x'.repeat(2197) } }],
    ['a YouTube one on a video made for kids', { YOUTUBE_SHORTS: { ...youtube, madeForKids: true, firstComment: 'Link' } }],
    ['a Threads one over 500 UTF-16 units', { THREADS: { firstComment: 'x'.repeat(501) } }]
  ])('refuses %s as invalid settings', async (_name, platformSettings) => {
    const fixture = createFixture({ publishProvider: 'POSTPROXY' });
    const response = await send(fixture.app, platformSettings).expect(400);
    expect(response.body.code).toBe('INVALID_PLATFORM_SETTINGS');
    await expectNothingStored(fixture);
  });
});
