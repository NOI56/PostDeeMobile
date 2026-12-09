import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createOwnerMutationLock } from './modules/account/ownerMutationLock.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import { createMockVideoStorage } from './modules/storage/videoStorage.js';
import { createMemorySupportBotSettingsStore } from './modules/supportBot/supportBot.js';
import { createMockSupportBotProvider } from './modules/supportBot/supportBotProvider.js';

describe('PostDee API scaffold', () => {
  const app = createApp();

  it('returns the health payload', async () => {
    const response = await request(app).get('/health').expect(200);

    expect(response.body).toEqual({
      status: 'ok',
      service: 'postdee-api'
    });
  });

  it('serves open service notices without sign-in', async () => {
    const response = await request(app).get('/support/status').expect(200);

    expect(response.body).toMatchObject({ status: 'ok', incidents: [] });
  });

  it('lets Dot answer a support message once an owner switched it on', async () => {
    const supportBotSettingsStore = createMemorySupportBotSettingsStore();
    await supportBotSettingsStore.set({ enabled: true, actorId: 'owner' });
    const botApp = createApp({ supportBotProvider: createMockSupportBotProvider(), supportBotSettingsStore });
    const { supportBotScheduler } = botApp.locals as { supportBotScheduler: { drain: () => Promise<void> } };
    // The chat is for paid plans (2026-12-09).
    await request(botApp).post('/billing/mock-success').set('x-postdee-user-id', 'bot-member').send({ plan: 'STARTER' }).expect(200);
    await request(botApp).post('/support/chat/messages').set('x-postdee-user-id', 'bot-member')
      .send({ id: '7d1f9c3a-2b4e-4c8a-9f10-000000000201', body: 'โพสต์ไม่ขึ้น' }).expect(201);
    await supportBotScheduler.drain();
    const read = await request(botApp).get('/support/chat').set('x-postdee-user-id', 'bot-member').expect(200);
    expect(read.body.bot).toEqual({ available: true });
    expect(read.body.access).toEqual({ canSend: true, supportEmail: 'postdee.support@gmail.com' });
    expect(read.body.messages.map((m: { sender: string }) => m.sender)).toEqual(['MEMBER', 'BOT']);
    // No open notice or signal, so the mock flags the team but Dot stays on.
    expect(read.body.thread).toMatchObject({ status: 'WAITING_TEAM', botEnabled: true, teamRequested: true });
  });

  it('keeps the free plan out of the chat, pointing it to the support email, while reading still works', async () => {
    const supportBotSettingsStore = createMemorySupportBotSettingsStore();
    await supportBotSettingsStore.set({ enabled: true, actorId: 'owner' });
    const botApp = createApp({ supportBotProvider: createMockSupportBotProvider(), supportBotSettingsStore });
    const member = (path: string) => request(botApp).post(path).set('x-postdee-user-id', 'free-member');
    for (const refused of [
      member('/support/chat/messages').send({ id: '7d1f9c3a-2b4e-4c8a-9f10-000000000401', body: 'ช่วยด้วย' }),
      member('/support/chat/messages').send({ id: '7d1f9c3a-2b4e-4c8a-9f10-000000000402', sticker: 'thanks' }),
      member('/support/chat/images?id=7d1f9c3a-2b4e-4c8a-9f10-000000000403').set('Content-Type', 'image/png').send(Buffer.from('png')),
      member('/support/chat/typing').send({}),
      member('/support/chat/handoff').send({})
    ]) {
      const response = await refused.expect(403);
      expect(response.body).toMatchObject({ status: 'error', code: 'SUPPORT_CHAT_PAID_PLAN_REQUIRED' });
      expect(response.body.message).toContain('postdee.support@gmail.com');
    }
    // A plan header from a mock client is not a purchase.
    await request(botApp).post('/support/chat/messages').set('x-postdee-user-id', 'free-member').set('x-postdee-subscription-plan', 'PRO')
      .send({ id: '7d1f9c3a-2b4e-4c8a-9f10-000000000404', body: 'ช่วยด้วย' }).expect(403);
    const read = await request(botApp).get('/support/chat').set('x-postdee-user-id', 'free-member').expect(200);
    expect(read.body.access).toEqual({ canSend: false, supportEmail: 'postdee.support@gmail.com', reason: 'PAID_PLAN_REQUIRED' });
    expect(read.body.messages).toEqual([]);
    // Buying a plan opens the chat at once.
    await request(botApp).post('/billing/mock-success').set('x-postdee-user-id', 'free-member').send({ plan: 'STARTER' }).expect(200);
    await member('/support/chat/messages').send({ id: '7d1f9c3a-2b4e-4c8a-9f10-000000000405', body: 'ช่วยด้วย' }).expect(201);
  });

  it('lets Dot tell a member about an area Sentry flagged, without error text', async () => {
    const supportBotSettingsStore = createMemorySupportBotSettingsStore();
    await supportBotSettingsStore.set({ enabled: true, actorId: 'owner' });
    const sentrySignalSource = { read: async () => ({ configured: true, checkedAt: '2026-10-28T03:00:00.000Z', failed: false,
      signals: [{ key: 'publish-tiktok' as const, label: 'การส่งโพสต์ไป TikTok', platform: 'TIKTOK', lastSeen: '2026-10-28T02:58:00.000Z',
        issues: [{ shortId: 'API-1', title: 'TypeError: secret detail', permalink: '', lastSeen: '2026-10-28T02:58:00.000Z', count: 3 }] }] }) };
    const botApp = createApp({ supportBotProvider: createMockSupportBotProvider(), supportBotSettingsStore, sentrySignalSource });
    const { supportBotScheduler } = botApp.locals as { supportBotScheduler: { drain: () => Promise<void> } };
    await request(botApp).post('/billing/mock-success').set('x-postdee-user-id', 'signal-member').send({ plan: 'PRO' }).expect(200);
    await request(botApp).post('/support/chat/messages').set('x-postdee-user-id', 'signal-member')
      .send({ id: '7d1f9c3a-2b4e-4c8a-9f10-000000000301', body: 'ส่ง TikTok ไม่ได้' }).expect(201);
    await supportBotScheduler.drain();
    const read = await request(botApp).get('/support/chat').set('x-postdee-user-id', 'signal-member').expect(200);
    const reply = read.body.messages.at(-1);
    expect(reply).toMatchObject({ sender: 'BOT' });
    expect(reply.body).toContain('การส่งโพสต์ไป TikTok');
    expect(reply.body).not.toContain('secret detail');
    expect(read.body.thread).toMatchObject({ status: 'WAITING_MEMBER', teamRequested: false });
  });

  it('does not expose the removed legacy clip review endpoint', async () => {
    await request(app)
      .post('/clip-reviews')
      .set('x-postdee-user-id', 'seller-legacy-review')
      .set('x-postdee-subscription-plan', 'PRO')
      .send({
        videoS3Key: 'uploads/legacy-demo.mp4',
        mode: 'VIDEO'
      })
      .expect(404);
  });

  it('guards the mutating HEAD fallback for billing subscription reads after owner deletion', async () => {
    const ownerMutationLock = createOwnerMutationLock();
    ownerMutationLock.markDeleted('seller-head-deleted');
    const guardedApp = createApp({ ownerMutationLock });

    await request(guardedApp)
      .head('/billing/subscription')
      .set('x-postdee-user-id', 'seller-head-deleted')
      .expect(409);
  });

  it('creates the app with ElevenLabs transcription, a Gemini key, and R2 configured', () => {
    const configuredApp = createApp({
      config: readServerConfig({
        TRANSCRIPTION_PROVIDER: 'elevenlabs',
        ELEVENLABS_API_KEY: 'elevenlabs-key',
        GEMINI_API_KEY: 'gemini-key',
        VIDEO_STORAGE: 'r2',
        CLOUDFLARE_R2_BUCKET: 'postdee-r2-temp'
      }),
      r2Client: {
        createPresignedUploadUrl: async () => 'https://r2.local/upload-url',
        createPresignedDownloadUrl: async () => 'https://r2.local/download-url',
        deleteObject: async () => undefined
      }
    });

    expect(configuredApp).toBeDefined();
  });

  it('wires the empty-backlog guard only into real PostPeer scheduler startup', async () => {
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.upsert({
      userId: 'staging-guard-test-user',
      platform: 'YOUTUBE_SHORTS',
      postPeerAccountId: 'postpeer-staging-youtube'
    });
    const guardedApp = createApp({
      config: readServerConfig({
        SOCIAL_PUBLISHER: 'postpeer',
        SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG: 'true',
        POSTPEER_API_KEY: 'test-postpeer-key'
      }),
      socialConnectionStore
    });

    await request(guardedApp)
      .post('/posts')
      .set('x-postdee-user-id', 'staging-guard-test-user')
      .set('x-postdee-subscription-plan', 'PRO')
      .send({
        caption: 'future staging guard test',
        videoS3Key: 'uploads/staging-guard-test-user/upload-1/video.mp4',
        platforms: ['YOUTUBE_SHORTS'],
        scheduledAt: new Date(Date.now() + 60 * 60 * 1000).toISOString()
      })
      .expect(201);

    await expect(guardedApp.locals.publishScheduler.start()).rejects.toThrow(
      'Social publishing activation blocked: 1 queued or publishing posts exist'
    );
  });
});

describe('Owner deletion guards on mutating reads', () => {
  it.each([
    '/billing/subscription/',
    '/Billing/Subscription',
    '/social-connections/',
    '/Social-Connections'
  ])('keeps the deletion guard on Express-compatible mutating reads at %s', async (path) => {
    const ownerId = 'seller-deleted-route-variant';
    const ownerMutationLock = createOwnerMutationLock();
    const ensure = vi.fn();
    const app = createApp({
      ownerMutationLock,
      prisma: { user: { upsert: ensure } } as never
    });
    ownerMutationLock.markDeleted(ownerId);
    await request(app).get(path).set('x-postdee-user-id', ownerId).expect(409);
    await request(app).head(path).set('x-postdee-user-id', ownerId).expect(409);
    expect(ensure).not.toHaveBeenCalled();
    expect(ownerMutationLock.debugStateSize()).toBe(0);
  });

  it.each(['/uploads/upload-1', '/Uploads/upload-1/'])('blocks upload status reconciliation after deletion at %s', async (path) => {
    const ownerId = 'seller-deleted-upload-status';
    const ownerMutationLock = createOwnerMutationLock();
    const get = vi.fn(async () => ({ sessionStatus: 'COMPLETED', upload: {} }));
    const app = createApp({
      ownerMutationLock,
      managedUploadService: { get, assertOwnerActive: async () => undefined } as never
    });
    ownerMutationLock.markDeleted(ownerId);
    await request(app).get(path).set('x-postdee-user-id', ownerId).expect(409);
    await request(app).head(path).set('x-postdee-user-id', ownerId).expect(409);
    expect(get).not.toHaveBeenCalled();
    expect(ownerMutationLock.debugStateSize()).toBe(0);
  });

  it('holds the owner barrier until an in-flight upload status reconciliation completes', async () => {
    const ownerId = 'seller-upload-status-drain';
    const ownerMutationLock = createOwnerMutationLock();
    let finishReconciliation!: () => void;
    let markStarted!: () => void;
    const started = new Promise<void>((resolve) => { markStarted = resolve; });
    const get = async () => {
      markStarted();
      await new Promise<void>((resolve) => { finishReconciliation = resolve; });
      return { sessionStatus: 'COMPLETED', upload: {} };
    };
    const app = createApp({
      ownerMutationLock,
      managedUploadService: { get, assertOwnerActive: async () => undefined } as never
    });
    const pending = request(app).get('/uploads/upload-1')
      .set('x-postdee-user-id', ownerId).then((response) => response);
    await started;
    let deletionEntered = false;
    const deletion = ownerMutationLock.acquire(ownerId).then((release) => {
      deletionEntered = true;
      release();
    });
    try {
      await Promise.resolve();
      expect(deletionEntered).toBe(false);
    } finally {
      finishReconciliation();
    }
    expect((await pending).status).toBe(200);
    await deletion;
    expect(deletionEntered).toBe(true);
    expect(ownerMutationLock.debugStateSize()).toBe(0);
  });
});

describe('Operational readiness wiring', () => {
  it('reports scheduler readiness separately from basic process health', async () => {
    const app = createApp();
    const scheduler = app.locals.publishScheduler;
    await request(app).get('/ready').expect(503);
    await request(app).get('/health').expect(200);
    await scheduler.start();
    try {
      const response = await request(app).get('/ready').expect(200);
      expect(response.headers['cache-control']).toBe('no-store');
      expect(response.body).toEqual({
        status: 'ok',
        service: 'postdee-api',
        checks: { database: 'ok', queue: 'ok' }
      });
      app.locals.shuttingDown = true;
      await request(app).get('/ready').expect(503);
      await request(app).get('/health').expect(200);
    } finally {
      scheduler.stop();
      await app.locals.closeResources();
    }
  });

  it('checks the relational database without writes and hides failures until it recovers', async () => {
    const query = vi.fn().mockRejectedValue(new Error('private database connection details'));
    const disconnect = vi.fn().mockResolvedValue(undefined);
    const app = createApp({ prisma: { $queryRawUnsafe: query, $disconnect: disconnect } as never });
    const scheduler = app.locals.publishScheduler;
    await scheduler.start();
    try {
      const failed = await request(app).get('/ready').expect(503);
      expect(failed.body.checks).toEqual({ database: 'unavailable', queue: 'ok' });
      expect(JSON.stringify(failed.body)).not.toContain('private database');
      expect(query).toHaveBeenCalledWith('SELECT 1');
      query.mockResolvedValue([{ '?column?': 1 }]);
      await request(app).get('/ready').expect(200);
      app.locals.shuttingDown = true;
      const queryCount = query.mock.calls.length;
      await request(app).get('/ready').expect(503);
      expect(query).toHaveBeenCalledTimes(queryCount);
    } finally {
      scheduler.stop();
      await scheduler.drain();
      await app.locals.closeResources();
    }
    expect(disconnect).toHaveBeenCalledOnce();
  });

  it('builds the deletion evidence sweeper only with a database and never starts it', async () => {
    expect(createApp().locals.deletionEvidenceSweeper).toBeUndefined();
    vi.useFakeTimers();
    try {
      const ownerDeleteMany = vi.fn(async () => ({ count: 0 }));
      const recordDeleteMany = vi.fn(async () => ({ count: 0 }));
      const app = createApp({ prisma: {
        $queryRawUnsafe: vi.fn(), $disconnect: vi.fn(),
        managedUploadOwner: { deleteMany: ownerDeleteMany }, adminAccountDeletion: { deleteMany: recordDeleteMany }
      } as never });
      await vi.advanceTimersByTimeAsync(48 * 60 * 60 * 1000);
      expect(ownerDeleteMany).not.toHaveBeenCalled();
      expect(recordDeleteMany).not.toHaveBeenCalled();

      // server.ts starts and stops it. Operator records are pruned even while
      // the admin console is off, because the table outlives that switch.
      await app.locals.deletionEvidenceSweeper.runOnce();
      expect(ownerDeleteMany).toHaveBeenCalledOnce();
      expect(recordDeleteMany).toHaveBeenCalledOnce();
    } finally {
      vi.useRealTimers();
    }
  });
});

describe('Home media preview application wiring', () => {
  it('signs storage media only for the authenticated opt-in post list', async () => {
    const ownerId = 'seller-app-preview';
    const videoS3Key = `uploads/${ownerId}/clip/video.mp4`;
    const downloadUrl = 'https://private-media.test/video.mp4?signature=test&expires=60';
    const createDownloadAccess = vi.fn(async (key: string) => ({
      videoS3Key: key,
      storageProvider: 'r2' as const,
      accessType: 'signed-url' as const,
      downloadUrl
    }));
    const app = createApp({
      videoStorage: { ...createMockVideoStorage(), createDownloadAccess }
    });
    await request(app).post('/posts')
      .set('x-postdee-user-id', ownerId)
      .set('x-postdee-phone-verified', 'true')
      .send({ caption: 'App media wiring', videoS3Key, platforms: ['TIKTOK'] })
      .expect(201);
    const legacy = await request(app).get('/posts')
      .set('x-postdee-user-id', ownerId).expect(200);
    expect(legacy.body.posts[0]).not.toHaveProperty('videoUrl');
    expect(createDownloadAccess).not.toHaveBeenCalled();
    const privateList = await request(app).get('/posts?includeMedia=true&limit=3')
      .set('x-postdee-user-id', ownerId).expect(200);
    expect(privateList.headers['cache-control']).toBe('private, no-store');
    expect(privateList.body.posts[0].videoUrl).toBe(downloadUrl);
    expect(createDownloadAccess).toHaveBeenCalledExactlyOnceWith(videoS3Key);
    const otherOwner = await request(app).get('/posts?includeMedia=true&limit=3')
      .set('x-postdee-user-id', 'seller-other-preview').expect(200);
    expect(otherOwner.body.posts).toEqual([]);
    expect(createDownloadAccess).toHaveBeenCalledOnce();
  });
});
