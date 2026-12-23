import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createOwnerOperationRouter } from './ownerOperationRouter.js';
import type { RunWithActiveOwner } from './ownerOperationQueue.js';
import { createOwnerOperationRunner } from './prismaOwnerOperationCoordinator.js';
import { registerRevenueCatRestoreRoutes } from '../billing/revenueCatRestoreRoutes.js';
import { registerCaptionRoutes } from '../captions/captionRoutes.js';
import { generateLocalAffiliateCaption, generateLocalRealClipCaption } from '../captions/captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from '../captions/captionUsageStore.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { PostPeerConnectProviderError } from '../socialConnections/postPeerConnectClient.js';
import { registerSocialConnectionRoutes } from '../socialConnections/socialConnectionRoutes.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createUserStore } from '../users/userStore.js';

const deferred = () => {
  let resolve!: () => void;
  const promise = new Promise<void>((done) => { resolve = done; });
  return { promise, resolve };
};

describe('owner operation route lifetime', () => {
  const fixture = () => {
    const entered = vi.fn();
    const completed = vi.fn();
    const run: RunWithActiveOwner = async (_ownerId, operation) => {
      entered();
      try { return await operation(); } finally { completed(); }
    };
    const app = express();
    const router = createOwnerOperationRouter(express.Router(), run);
    const auth: express.RequestHandler = (_request, response, next) => {
      response.locals.authUser = { id: 'owner-a', provider: 'mock' };
      next();
    };
    app.use(router);
    return { app, router, auth, entered, completed };
  };

  it('keeps ownership after response.end until async finally cleanup settles', async () => {
    const { app, router, auth, entered, completed } = fixture();
    const gate = deferred();
    const started = deferred();
    router.post('/ai-edits/plan', auth, async (_request, response) => {
      try { response.json({ status: 'ok' }); } finally {
        started.resolve();
        await gate.promise;
      }
    });
    const response = await request(app).post('/ai-edits/plan');
    await started.promise;
    expect(response.status).toBe(200);
    expect(entered).toHaveBeenCalledOnce();
    expect(completed).not.toHaveBeenCalled();
    gate.resolve();
    await vi.waitFor(() => expect(completed).toHaveBeenCalledOnce());
  });

  it.each(['/AUTH/ME/', '/SOCIAL-CONNECTIONS/', '/BILLING/SUBSCRIPTION/', '/UPLOADS/session-a/'])(
    'tracks the full handler of mutating GET %s', async (path) => {
    const { app, router, auth, entered, completed } = fixture();
    router.get(path, auth, async (_request, response) => { response.json({ status: 'ok' }); });
    await request(app).get(path).expect(200);
    expect(entered).toHaveBeenCalledOnce();
    await vi.waitFor(() => expect(completed).toHaveBeenCalledOnce());
  });

  it('does not acquire an active-operation ticket for deletion or readiness', async () => {
    const { app, router, auth, entered } = fixture();
    router.delete('/ACCOUNT/', auth, async (_request, response) => { response.json({ status: 'ok' }); });
    router.get('/ACCOUNT/DELETION-READINESS/', auth, async (_request, response) => { response.json({ status: 'ok' }); });
    await request(app).delete('/ACCOUNT/').expect(200);
    await request(app).get('/ACCOUNT/DELETION-READINESS/').expect(200);
    expect(entered).not.toHaveBeenCalled();
  });

  it('rejects admission before calling the route', async () => {
    const app = express();
    const denied: RunWithActiveOwner = async () => { throw new Error('denied'); };
    const router = createOwnerOperationRouter(express.Router(), denied);
    const work = vi.fn();
    router.post('/uploads', (_request, response, next) => {
      response.locals.authUser = { id: 'owner-a', provider: 'mock' }; next();
    }, work);
    app.use(router);
    app.use((_error: unknown, _request: express.Request, response: express.Response, _next: express.NextFunction) => {
      response.status(409).json({ status: 'error' });
    });
    await request(app).post('/uploads').expect(409);
    expect(work).not.toHaveBeenCalled();
  });
  it.each([
    ['/POSTS/SUBMISSIONS/RECOVER/', false],
    ['/posts/submissions/recover-extra', true]
  ])('only the exact read-only recovery route releases a 503 ticket: %s', async (path, retained) => {
    const release = vi.fn(async () => undefined);
    const run = createOwnerOperationRunner({ admit: async () => 'read-ticket', release });
    const app = express();
    const router = createOwnerOperationRouter(express.Router(), run);
    router.post(path, (_request, response, next) => {
      response.locals.authUser = { id: 'owner', provider: 'mock' }; next();
    }, async (_request, response) => { response.status(503).json({ code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE' }); });
    app.use(router);
    await request(app).post(path).expect(503);
    if (retained) expect(release).not.toHaveBeenCalled();
    else await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'read-ticket'));
  });

  it('protects chained route registrations too', async () => {
    const { app, router, auth, entered } = fixture();
    const handler: express.RequestHandler = async (_request, response) => { response.json({ status: 'ok' }); };
    router.post('/first', auth, handler).post('/second', auth, handler);
    await request(app).post('/first').expect(200);
    await request(app).post('/second').expect(200);
    expect(entered).toHaveBeenCalledTimes(2);
  });

  it.each([
    ['SOCIAL_CONNECTION_UNAVAILABLE', false],
    ['STORE_VERIFIER_NOT_CONFIGURED', false],
    ['REVENUECAT_RESYNC_NOT_CONFIGURED', false],
    ['GOOGLE_PLAY_ACCESS_TOKEN_NOT_CONFIGURED', false],
    ['APPLE_ROOT_CERTIFICATES_NOT_CONFIGURED', false],
    ['TIKTOK_PUBLISHING_UNAVAILABLE', false],
    ['TIKTOK_CREATOR_INFO_UNAVAILABLE', false],
    ['TIKTOK_CREATOR_INFO_INVALID', false],
    ['AI_MEDIA_BUSY', false],
    ['AGE_CONFIRMATION_UNAVAILABLE', false],
    // Only the social connection routes answer it; they never create a post.
    ['SOCIAL_CONNECTION_FAILED', false],
    // POST /posts answers these before it stores or sends anything.
    ['SOCIAL_PUBLISHING_UNAVAILABLE', false],
    ['PLATFORM_TARGET_LOOKUP_FAILED', false],
    ['FREE_WELCOME_UNAVAILABLE', false],
    ['PUBLISH_OUTCOME_UNKNOWN', true],
    ['POST_PUBLISH_FAILED', true]
  ])('retains only uncertain remote error %s', async (code, retained) => {
    const release = vi.fn(async () => undefined);
    const run = createOwnerOperationRunner({ admit: async () => 'operation-a', release });
    const app = express();
    const router = createOwnerOperationRouter(express.Router(), run);
    router.post('/action', (_request, response, next) => {
      response.locals.authUser = { id: 'owner-a', provider: 'mock' }; next();
    }, async (_request, response) => { response.status(503).json({ status: 'error', code }); });
    app.use(router);
    await request(app).post('/action').expect(503);
    if (retained) expect(release).not.toHaveBeenCalled();
    else await vi.waitFor(() => expect(release).toHaveBeenCalledOnce());
  });

  const ticketApp = (ticket: string) => {
    const release = vi.fn(async () => undefined);
    const run = createOwnerOperationRunner({ admit: async () => ticket, release });
    const app = express();
    app.use(express.json());
    const router = createOwnerOperationRouter(express.Router(), run);
    const auth: express.RequestHandler = (_request, response, next) => {
      response.locals.authUser = { id: 'owner', provider: 'mock' }; next();
    };
    const errors: unknown[] = [];
    const finish = () => {
      app.use(router);
      app.use((error: unknown, _request: express.Request, response: express.Response, _next: express.NextFunction) => {
        errors.push(error);
        response.status(500).json({ status: 'error' });
      });
    };
    return { app, router, auth, release, errors, finish };
  };

  it('releases a social connection refresh that answers SOCIAL_CONNECTION_FAILED', async () => {
    const { app, router, auth, release, finish } = ticketApp('refresh-ticket');
    const store = createInMemorySocialConnectionStore();
    await store.setProfileId({ userId: 'owner', profileId: 'profile-a' });
    const listIntegrations = vi.fn(async () => { throw new PostPeerConnectProviderError(503); });
    registerSocialConnectionRoutes(router, auth, {
      store, userStore: createUserStore(),
      connectClient: { supportsIntegrationCleanup: true, createProfile: vi.fn(), createConnectUrl: vi.fn(),
        listIntegrations, disconnectIntegration: vi.fn() }
    });
    finish();
    const response = await request(app).post('/social-connections/refresh').send({}).expect(502);
    expect(response.body.code).toBe('SOCIAL_CONNECTION_FAILED');
    expect(listIntegrations).toHaveBeenCalledOnce();
    await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'refresh-ticket'));
  });

  it.each(['/auth/me', '/social-connections', '/billing/subscription', '/uploads/upload-a'])(
    'releases mutating read %s after a thrown error or a 5xx answer', async (path) => {
    for (const failure of ['throw', 'answer'] as const) {
      const { app, router, auth, release, errors, finish } = ticketApp('read-ticket');
      const failed = new Error('database unavailable');
      router.get(path, auth, async (_request, response) => {
        if (failure === 'throw') throw failed;
        response.status(503).json({ status: 'error', code: 'UNLISTED_READ_FAILURE' });
      });
      finish();
      await request(app).get(path).expect(failure === 'throw' ? 500 : 503);
      await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'read-ticket'));
      // The original error still reaches Express' error handling.
      expect(errors).toEqual(failure === 'throw' ? [failed] : []);
    }
  });

  // One failed purchase check or upload used to keep its ticket, and two hours
  // later the member could not delete the account without support.
  it.each([
    ['post', '/billing/revenuecat/resync'],
    ['post', '/BILLING/STORE/VERIFY/'],
    ['post', '/billing/extra-account-sets/refresh'],
    ['post', '/uploads'],
    ['post', '/uploads/upload-a/parts/2'],
    ['post', '/uploads/upload-a/complete'],
    ['delete', '/uploads/upload-a'],
    ['post', '/link-in-bio/publish'],
    ['post', '/link-in-bio/images'],
    ['put', '/link-in-bio/draft-images'],
    ['post', '/support/chat/images'],
    ['post', '/devices'],
    ['put', '/channel-presets/preset-a'],
    ['put', '/caption-style-memory/settings'],
    ['delete', '/templates/template-a']
  ] as const)('releases a write that never reaches a social network: %s %s', async (method, path) => {
    for (const failure of ['throw', 'answer'] as const) {
      const { app, router, auth, release, errors, finish } = ticketApp('local-ticket');
      const failed = new Error('storage unavailable');
      router[method](path, auth, async (_request, response) => {
        if (failure === 'throw') throw failed;
        response.status(502).json({ status: 'error', code: 'UNLISTED_WRITE_FAILURE' });
      });
      finish();
      await request(app)[method](path).expect(failure === 'throw' ? 500 : 502);
      await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'local-ticket'));
      // The original error still reaches Express' error handling.
      expect(errors).toEqual(failure === 'throw' ? [failed] : []);
    }
  });

  it.each([
    '/posts/post-a/publish-now', '/captions/generate-from-clip', '/social-connections/TIKTOK/connect',
    '/billings', '/uploads-extra', '/devices-extra'
  ])('keeps the ticket of any other write that fails: %s', async (path) => {
    for (const failure of ['throw', 'answer'] as const) {
      const { app, router, auth, release, finish } = ticketApp('kept-ticket');
      const settled = deferred();
      router.post(path, auth, async (_request, response) => {
        try {
          if (failure === 'throw') throw new Error('provider outcome unknown');
          response.status(502).json({ status: 'error', code: 'UNLISTED_WRITE_FAILURE' });
        } finally { settled.resolve(); }
      });
      finish();
      await request(app).post(path).expect(failure === 'throw' ? 500 : 502);
      await settled.promise;
      await new Promise<void>((resolve) => setImmediate(resolve));
      expect(release).not.toHaveBeenCalled();
    }
  });

  it('releases a purchase check that could not reach the store service', async () => {
    const { app, router, auth, release, finish } = ticketApp('resync-ticket');
    const loadSubscriber = vi.fn(async () => { throw new Error('lookup timed out'); });
    registerRevenueCatRestoreRoutes({
      router, authMiddleware: auth, config: { billingProvider: 'revenuecat' } as never,
      subscriberClient: { loadSubscriber }, userStore: createUserStore(), subscriptionStore: createSubscriptionStore()
    });
    finish();
    const response = await request(app).post('/billing/revenuecat/resync').send({}).expect(502);
    expect(response.body.code).toBe('REVENUECAT_RESYNC_FAILED');
    expect(loadSubscriber).toHaveBeenCalledOnce();
    await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'resync-ticket'));
  });

  it('releases a HEAD request on a mutating read that throws', async () => {
    const { app, router, auth, release, finish } = ticketApp('head-ticket');
    router.get('/billing/subscription', auth, async () => { throw new Error('database unavailable'); });
    finish();
    await request(app).head('/billing/subscription').expect(500);
    await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'head-ticket'));
  });

  it.each(['throw', 'answer'] as const)('still retains a posting route after a %s', async (failure) => {
    const { app, router, auth, release, finish } = ticketApp('post-ticket');
    const settled = deferred();
    router.post('/posts', auth, async (_request, response) => {
      try {
        if (failure === 'throw') throw new Error('provider outcome unknown');
        response.status(502).json({ status: 'error' });
      } finally { settled.resolve(); }
    });
    finish();
    await request(app).post('/posts').send({}).expect(failure === 'throw' ? 500 : 502);
    await settled.promise;
    await new Promise<void>((resolve) => setImmediate(resolve));
    expect(release).not.toHaveBeenCalled();
  });

  it('does not release running handler work when the HTTP client disconnects', async () => {
    const { app, router, auth, completed } = fixture();
    const gate = deferred();
    const started = deferred();
    router.post('/uploads', auth, async (_request, response) => {
      started.resolve();
      await gate.promise;
      response.json({ status: 'ok' });
    });
    const call = request(app).post('/uploads');
    const outcome = call.then(() => 'complete', () => 'disconnected');
    try {
      await started.promise;
      call.abort();
      await outcome;
      expect(completed).not.toHaveBeenCalled();
    } finally {
      gate.resolve();
    }
    await vi.waitFor(() => expect(completed).toHaveBeenCalledOnce());
  });

  it.each([
    { path: '/captions/generate-from-clip', status: 504, quota: { charged: false, chargedCredits: 0 }, retained: false },
    { path: '/CAPTIONS/GENERATE-FROM-CLIP/', status: 504, quota: { charged: false, chargedCredits: 0 }, retained: false },
    { path: '/captions/generate-from-clip', status: 504, quota: { charged: true, chargedCredits: 1 }, retained: true },
    { path: '/captions/generate-from-clip', status: 504, quota: { charged: false, chargedCredits: 1 }, retained: true },
    { path: '/captions/generate-from-clip', status: 504, quota: undefined, retained: true },
    { path: '/captions/generate-from-clip', status: 503, quota: { charged: false, chargedCredits: 0 }, retained: true },
    { path: '/posts', status: 504, quota: { charged: false, chargedCredits: 0 }, retained: true }
  ])('releases only the exact refunded caption timeout: $path / $status / $quota', async ({ path, status, quota, retained }) => {
    const release = vi.fn(async () => undefined);
    const run = createOwnerOperationRunner({ admit: async () => 'caption-ticket', release });
    const app = express();
    const router = createOwnerOperationRouter(express.Router(), run);
    router.post(path, (_request, response, next) => {
      response.locals.authUser = { id: 'owner', provider: 'mock' }; next();
    }, async (_request, response) => { response.status(status).json({ code: 'CAPTION_GENERATION_TIMEOUT', quota }); });
    app.use(router);
    await request(app).post(path).expect(status);
    if (retained) expect(release).not.toHaveBeenCalled();
    else await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'caption-ticket'));
  });

  it.each([
    { disconnect: false, refunded: true }, { disconnect: true, refunded: true },
    { disconnect: false, refunded: false }, { disconnect: true, refunded: false }
  ])('holds the actual caption ticket until refund settles (disconnect=$disconnect / refunded=$refunded)', async ({ disconnect, refunded }) => {
    const release = vi.fn(async () => undefined);
    const run = createOwnerOperationRunner({ admit: async () => 'caption-ticket', release });
    const app = express();
    app.use(express.json());
    const router = createOwnerOperationRouter(express.Router(), run);
    const usage = createInMemoryRealClipCaptionUsageStore();
    const releaseUsage = usage.release!;
    const refundStarted = deferred();
    const refund = deferred();
    const providerStarted = deferred();
    const provider = deferred();
    vi.spyOn(usage, 'release').mockImplementationOnce(async record => {
      refundStarted.resolve();
      await refund.promise;
      return refunded ? releaseUsage(record) : false;
    });
    const auth: express.RequestHandler = (_request, response, next) => {
      response.locals.authUser = { id: 'owner', provider: 'mock', subscriptionPlan: 'STARTER' }; next();
    };
    const subscriptions = createSubscriptionStore();
    vi.spyOn(subscriptions, 'getPlan').mockResolvedValue('STARTER');
    registerCaptionRoutes(router, { generate: async () => generateLocalAffiliateCaption(['เมนู']) }, auth, subscriptions,
      undefined, usage, { generate: async input => {
        providerStarted.resolve(); await provider.promise;
        return { ...generateLocalRealClipCaption(input), model: 'test-ai' };
      } }, async () => ({ data: new Uint8Array([1]), mimeType: 'audio/mp4' }), undefined, undefined,
      { captionGenerationTimeoutMs: disconnect ? 1000 : 20 });
    app.use(router);
    const call = request(app).post('/captions/generate-from-clip').send({ videoS3Key: 'uploads/owner/clip/video.mp4' });
    const outcome = call.then(response => response, () => undefined);
    try {
      await providerStarted.promise;
      if (disconnect) call.abort();
      await refundStarted.promise;
      expect(release).not.toHaveBeenCalled();
      refund.resolve();
      const response = await outcome;
      if (!disconnect) expect(response?.status).toBe(504);
      if (refunded) await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'caption-ticket'));
      else {
        await new Promise<void>(resolve => setImmediate(resolve));
        expect(release).not.toHaveBeenCalled();
      }
      expect(await usage.countForMonth({ userId: 'owner', monthKey: new Date().toISOString().slice(0, 7) })).toBe(refunded ? 0 : 1);
    } finally { refund.resolve(); provider.resolve(); }
  });
});
