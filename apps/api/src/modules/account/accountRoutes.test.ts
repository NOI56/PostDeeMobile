import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { withOwnerLifecycleFixture } from '../../../test/ownerLifecycleFixture.js';
import type { PostPeerConnectClient } from '../socialConnections/postPeerConnectClient.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createInMemoryMonthlyAddonStore } from '../billing/monthlyAddonStore.js';
import type { VideoStorage } from '../storage/videoStorage.js';
import {
  ManagedUploadServiceError,
  type ManagedUploadService
} from '../uploads/managedUploadService.js';

describe('account routes', () => {
  const ownedUploadKey = (userId: string, fileName: string, uploadId = 'clip') =>
    'uploads/' + encodeURIComponent(userId) + '/' + uploadId + '/' + fileName;
  const createPostAs = (app: ReturnType<typeof createApp>, userId: string) =>
    request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .send({
        caption: 'ของดีบอกต่อ',
        videoS3Key: ownedUploadKey(userId, 'demo.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO'
      })
      .expect(201);

  const createTemplateAs = (app: ReturnType<typeof createApp>, userId: string) =>
    request(app)
      .post('/templates')
      .set('x-postdee-user-id', userId)
      .send({ title: 'โปรโมชั่น', body: 'ลดราคาวันนี้' })
      .expect(201);

  const createFirebaseConfig = ({ deletionEnabled = true } = {}) =>
    readServerConfig({
      AUTH_PROVIDER: 'firebase',
      FIREBASE_PROJECT_ID: 'postdee-test',
      FIREBASE_AUTH_DELETE_ENABLED: String(deletionEnabled)
    });

  const createFirebaseVerifier = (userId: string) => ({
    verifyIdToken: vi.fn(async () => ({
      id: userId,
      provider: 'firebase' as const,
      authenticatedAtSeconds: Math.floor(Date.now() / 1000)
    }))
  });

  const createTemplateWithFirebase = (app: ReturnType<typeof createApp>) =>
    request(app)
      .post('/templates')
      .set('authorization', 'Bearer firebase-token')
      .send({ title: 'Firebase template', body: 'Delete retry data' })
      .expect(201);

  const createTestVideoStorage = (
    deleteAllVideosForOwner: VideoStorage['deleteAllVideosForOwner'] = vi.fn(async () => undefined)
  ): VideoStorage => ({
    supportsOwnerCleanup: true,
    createUpload: vi.fn(),
    createDownloadAccess: vi.fn(),
    deleteVideo: vi.fn(async () => undefined),
    deleteAllVideosForOwner
  });

  const createPostPeerCleanupClient = (
    overrides: Partial<PostPeerConnectClient> = {}
  ): PostPeerConnectClient => ({
    supportsIntegrationCleanup: true,
    createProfile: vi.fn(async () => ({ profileId: 'profile-1' })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://postpeer.test/connect' })),
    listIntegrations: vi.fn(async () => []),
    disconnectIntegration: vi.fn(async () => undefined),
    ...overrides
  });

  const createManagedUploadCleanupService = ({
    assertOwnerActive = vi.fn(async () => undefined),
    prepareOwnerDeletion = vi.fn(async () => undefined),
    finishOwnerDeletion = vi.fn(async () => undefined)
  } = {}) =>
    ({
      assertOwnerActive,
      prepareOwnerDeletion,
      finishOwnerDeletion
    }) as unknown as ManagedUploadService;

  it('blocks authenticated mutations after the account deletion barrier is set', async () => {
    const assertOwnerActive = vi.fn(async () => {
      throw new ManagedUploadServiceError(
        409,
        'ACCOUNT_DELETION_IN_PROGRESS',
        'Account deletion is in progress.'
      );
    });
    const app = createApp({
      managedUploadService: createManagedUploadCleanupService({
        assertOwnerActive
      })
    });

    await request(app)
      .post('/templates')
      .set('x-postdee-user-id', 'seller-deleting')
      .send({ title: 'Late template', body: 'Must not be created' })
      .expect(409)
      .expect(({ body }) => {
        expect(body.code).toBe('ACCOUNT_DELETION_IN_PROGRESS');
      });

    expect(assertOwnerActive).toHaveBeenCalledWith('seller-deleting');
  });

  it('keeps an aborted mutation inside the owner barrier until its durable handler completes', async () => {
    const userId = 'seller-aborted-mutation-delete-race';
    let markUploadCheckStarted!: () => void;
    let releaseUploadCheck!: () => void;
    const uploadCheckStarted = new Promise<void>((resolve) => {
      markUploadCheckStarted = resolve;
    });
    const uploadCheckGate = new Promise<void>((resolve) => {
      releaseUploadCheck = resolve;
    });
    const prepareOwnerDeletion = vi.fn(async () => undefined);
    const managedUploadService = {
      assertOwnerActive: vi.fn(async () => undefined),
      assertReadyForUse: vi.fn(async () => {
        markUploadCheckStarted();
        await uploadCheckGate;
      }),
      prepareOwnerDeletion,
      finishOwnerDeletion: vi.fn(async () => undefined)
    } as unknown as ManagedUploadService;
    const app = createApp({ managedUploadService });
    const mutationRequest = request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .send({
        clientRequestId: 'aborted-mutation-delete-race',
        caption: 'Finish durable boundary after client abort',
        videoS3Key: ownedUploadKey(userId, 'aborted-mutation.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO'
      });
    const mutationOutcome = mutationRequest.then(
      () => 'completed' as const,
      () => 'aborted' as const
    );

    await uploadCheckStarted;
    mutationRequest.abort();
    let deletionSettled = false;
    const deletionResponse = request(app)
      .delete('/account')
      .set('x-postdee-user-id', userId)
      .then((response) => {
        deletionSettled = true;
        return response;
      });
    await new Promise<void>((resolve) => setImmediate(resolve));

    expect(deletionSettled).toBe(false);
    expect(prepareOwnerDeletion).not.toHaveBeenCalled();

    releaseUploadCheck();
    expect(await mutationOutcome).toBe('aborted');
    expect((await deletionResponse).status).toBe(200);
    expect(prepareOwnerDeletion).toHaveBeenCalledOnce();
  });

  it('lets an in-flight durable post finish before account deletion cleans it', async () => {
    const userId = 'seller-durable-post-delete-race';
    let markUploadCheckStarted!: () => void;
    let releaseUploadCheck!: () => void;
    const uploadCheckStarted = new Promise<void>((resolve) => {
      markUploadCheckStarted = resolve;
    });
    const uploadCheckGate = new Promise<void>((resolve) => {
      releaseUploadCheck = resolve;
    });
    const prepareOwnerDeletion = vi.fn(async () => undefined);
    const managedUploadService = {
      assertOwnerActive: vi.fn(async () => undefined),
      assertReadyForUse: vi.fn(async () => {
        markUploadCheckStarted();
        await uploadCheckGate;
      }),
      prepareOwnerDeletion,
      finishOwnerDeletion: vi.fn(async () => undefined)
    } as unknown as ManagedUploadService;
    const app = createApp({ managedUploadService });
    const postResponse = request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .send({
        clientRequestId: 'durable-post-delete-race',
        caption: 'Finish before deletion cleanup',
        videoS3Key: ownedUploadKey(userId, 'durable.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO'
      })
      .then((response) => response);

    await uploadCheckStarted;
    let deletionSettled = false;
    const deletionResponse = request(app)
      .delete('/account')
      .set('x-postdee-user-id', userId)
      .then((response) => {
        deletionSettled = true;
        return response;
      });
    await new Promise<void>((resolve) => setImmediate(resolve));
    expect(deletionSettled).toBe(false);
    expect(prepareOwnerDeletion).not.toHaveBeenCalled();

    releaseUploadCheck();
    expect((await postResponse).status).toBe(201);
    expect((await deletionResponse).status).toBe(200);
    expect(prepareOwnerDeletion).toHaveBeenCalledOnce();
    await request(app)
      .get('/posts')
      .set('x-postdee-user-id', userId)
      .expect(200)
      .expect({ status: 'ok', posts: [] });
  });

  it('permanently deletes all data for the authenticated user', async () => {
    const app = createApp();

    await createPostAs(app, 'seller-to-delete');
    await createTemplateAs(app, 'seller-to-delete');

    const postsBefore = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', 'seller-to-delete')
      .expect(200);
    expect(postsBefore.body.posts).toHaveLength(1);

    const deleteResponse = await request(app)
      .delete('/account')
      .set('x-postdee-user-id', 'seller-to-delete')
      .expect(200);
    expect(deleteResponse.body).toEqual({ status: 'ok' });

    const postsAfter = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', 'seller-to-delete')
      .expect(200);
    expect(postsAfter.body.posts).toEqual([]);

    const templatesAfter = await request(app)
      .get('/templates')
      .set('x-postdee-user-id', 'seller-to-delete')
      .expect(200);
    expect(templatesAfter.body.templates).toEqual([]);
  });

  it('removes saved channel presets when the account is deleted', async () => {
    const app = createApp();
    const createPresetAs = (userId: string) => request(app)
      .post('/channel-presets')
      .set('x-postdee-user-id', userId)
      .send({
        name: 'ช่องทางประจำ',
        channels: [{ platform: 'TIKTOK', connectionId: null, settings: { mode: 'inboxDraft' } }]
      })
      .expect(201);
    await createPresetAs('preset-seller-to-delete');
    await createPresetAs('preset-seller-to-delete');
    await createPresetAs('preset-seller-kept');

    await request(app).delete('/account').set('x-postdee-user-id', 'preset-seller-to-delete').expect(200);

    const deleted = await request(app).get('/channel-presets')
      .set('x-postdee-user-id', 'preset-seller-to-delete').expect(200);
    expect(deleted.body).toEqual({ status: 'ok', presets: [], limit: 3 });
    const kept = await request(app).get('/channel-presets')
      .set('x-postdee-user-id', 'preset-seller-kept').expect(200);
    expect(kept.body.presets).toHaveLength(1);
  });

  it('removes the saved caption style memory when the account is deleted', async () => {
    const app = createApp();
    const saveStyleAs = (userId: string) => request(app)
      .put('/caption-style-memory/slots/1/th')
      .set('x-postdee-user-id', userId)
      .send({ tone: 'friendly', length: 'short', emoji: 'none', examples: ['ตัวอย่างแคปชัน'] })
      .expect(200);
    await saveStyleAs('style-seller-to-delete');
    await saveStyleAs('style-seller-kept');

    await request(app).delete('/account').set('x-postdee-user-id', 'style-seller-to-delete').expect(200);

    const deleted = await request(app).get('/caption-style-memory')
      .set('x-postdee-user-id', 'style-seller-to-delete').expect(200);
    expect(deleted.body.memory).toEqual({ stored: false, rememberEdits: true, slots: [], updatedAt: null });
    const kept = await request(app).get('/caption-style-memory')
      .set('x-postdee-user-id', 'style-seller-kept').expect(200);
    expect(kept.body.memory.slots).toHaveLength(1);
  });

  it('removes the support chat conversation when the account is deleted', async () => {
    const app = createApp();
    // The chat is for paid plans (2026-12-09).
    const send = async (userId: string, id: string) => {
      await request(app).post('/billing/mock-success').set('x-postdee-user-id', userId).send({ plan: 'STARTER' }).expect(200);
      await request(app).post('/support/chat/messages')
        .set('x-postdee-user-id', userId).send({ id, body: 'ช่วยดูโพสต์ให้หน่อย' }).expect(201);
    };
    await send('chat-seller-to-delete', '7d1f9c3a-2b4e-4c8a-9f10-000000000101');
    await send('chat-seller-kept', '7d1f9c3a-2b4e-4c8a-9f10-000000000102');

    await request(app).delete('/account').set('x-postdee-user-id', 'chat-seller-to-delete').expect(200);

    const deleted = await request(app).get('/support/chat').set('x-postdee-user-id', 'chat-seller-to-delete').expect(200);
    expect(deleted.body).toMatchObject({ thread: null, messages: [] });
    const kept = await request(app).get('/support/chat').set('x-postdee-user-id', 'chat-seller-kept').expect(200);
    expect(kept.body.messages).toHaveLength(1);
  });

  it("leaves other users' data intact", async () => {
    const app = createApp();

    await createPostAs(app, 'seller-a');
    await createPostAs(app, 'seller-b');

    await request(app)
      .delete('/account')
      .set('x-postdee-user-id', 'seller-a')
      .expect(200);

    const sellerAPosts = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', 'seller-a')
      .expect(200);
    expect(sellerAPosts.body.posts).toEqual([]);

    const sellerBPosts = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', 'seller-b')
      .expect(200);
    expect(sellerBPosts.body.posts).toHaveLength(1);
  });

  it('removes add-on ownership on deletion and retains transaction replay protection', async () => {
    const monthlyAddonStore = createInMemoryMonthlyAddonStore();
    const app = createApp({ monthlyAddonStore });
    const now = new Date().toISOString();
    const purchase = {
      userId: 'addon-account-delete', productId: 'postdee_post100_caption50',
      transactionId: 'account-delete-purchase', store: 'PLAY_STORE',
      environment: 'SANDBOX', purchasedAt: now
    };
    await monthlyAddonStore.applyPurchase(purchase);
    await monthlyAddonStore.applyPurchase({
      ...purchase, userId: 'addon-other-owner', transactionId: 'other-purchase'
    });

    await request(app).delete('/account')
      .set('x-postdee-user-id', purchase.userId).expect(200);

    expect(await monthlyAddonStore.readCredits({ userId: purchase.userId, now }))
      .toEqual({ postUnits: 0, aiCaptions: 0 });
    expect(await monthlyAddonStore.readCredits({ userId: 'addon-other-owner', now }))
      .toEqual({ postUnits: 100, aiCaptions: 50 });
    await expect(monthlyAddonStore.applyPurchase({ ...purchase, userId: 'addon-other-owner' }))
      .rejects.toThrow('already linked');
    expect(await monthlyAddonStore.applyPurchase(purchase))
      .toMatchObject({ applied: false, revoked: true });
  });

  it('removes social connections when the account is deleted', async () => {
    const socialConnectionStore = createInMemorySocialConnectionStore();
    const app = createApp({ socialConnectionStore });

    await socialConnectionStore.upsert({
      userId: 'seller-social-delete',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-tiktok-delete'
    });

    await request(app)
      .delete('/account')
      .set('x-postdee-user-id', 'seller-social-delete')
      .expect(200);

    await expect(
      socialConnectionStore.getAccountId({
        userId: 'seller-social-delete',
        platform: 'TIKTOK'
      })
    ).resolves.toBeUndefined();
  });

  it('does not mutate Firebase-backed accounts when identity deletion is disabled', async () => {
    const userId = 'firebase-disabled-delete';
    const app = createApp({
      config: createFirebaseConfig({ deletionEnabled: false }),
      firebaseVerifier: createFirebaseVerifier(userId)
    });

    await createTemplateWithFirebase(app);

    const response = await request(app)
      .delete('/account')
      .set('authorization', 'Bearer firebase-token')
      .expect(503);

    expect(response.body.code).toBe('ACCOUNT_DELETION_UNAVAILABLE');
    const templates = await request(app)
      .get('/templates')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);
    expect(templates.body.templates).toHaveLength(1);
  });

  it('reports account deletion readiness before the mobile app revokes Apple access', async () => {
    const userId = 'firebase-ready-delete';
    const app = createApp({
      config: createFirebaseConfig(),
      firebaseVerifier: createFirebaseVerifier(userId),
      videoStorage: createTestVideoStorage(),
      accountIdentityDeleter: {
        deleteIdentity: vi.fn(async () => undefined)
      }
    });

    await request(app)
      .get('/account/deletion-readiness')
      .set('authorization', 'Bearer firebase-token')
      .expect(200, { status: 'ok', identityAlreadyDeleted: false });
  });

  it('fails readiness when a PostPeer profile exists but external cleanup is unavailable', async () => {
    const userId = 'postpeer-not-ready';
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setProfileId({ userId, profileId: 'profile-not-ready' });
    const app = createApp({
      socialConnectionStore,
      postPeerConnectClient: createPostPeerCleanupClient({
        supportsIntegrationCleanup: false,
        disconnectIntegration: undefined
      })
    });

    const response = await request(app)
      .get('/account/deletion-readiness')
      .set('x-postdee-user-id', userId)
      .expect(503);

    expect(response.body.code).toBe('ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE');
  });

  it('disconnects every external PostPeer integration before deleting account data', async () => {
    const userId = 'postpeer-external-delete';
    const calls: string[] = [];
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setProfileId({ userId, profileId: 'profile-delete' });
    await socialConnectionStore.upsert({
      userId,
      platform: 'TIKTOK',
      postPeerAccountId: 'int-tiktok'
    });
    const postPeerConnectClient = createPostPeerCleanupClient({
      listIntegrations: vi.fn<NonNullable<PostPeerConnectClient['listIntegrations']>>(async () => {
        calls.push('list');
        return [
          { id: 'int-tiktok', platform: 'TIKTOK' },
          { id: 'int-future-platform' }
        ];
      }),
      disconnectIntegration: vi.fn(async ({ integrationId }) => {
        calls.push(`disconnect:${integrationId}`);
      }),
      deleteProfile: vi.fn(async ({ profileId }) => {
        calls.push(`delete-profile:${profileId}`);
      })
    });
    const managedUploadService = createManagedUploadCleanupService({
      prepareOwnerDeletion: vi.fn(async () => {
        calls.push('barrier');
      })
    });
    const app = createApp({
      socialConnectionStore,
      postPeerConnectClient,
      managedUploadService,
      videoStorage: createTestVideoStorage(
        vi.fn(async () => {
          calls.push('media');
        })
      )
    });
    await createTemplateAs(app, userId);

    await request(app).delete('/account').set('x-postdee-user-id', userId).expect(200);

    expect(calls).toEqual([
      'barrier',
      'list',
      'disconnect:int-tiktok',
      'disconnect:int-future-platform',
      'delete-profile:profile-delete',
      'media'
    ]);
    const templates = await request(app)
      .get('/templates')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(templates.body.templates).toEqual([]);
  });

  it('keeps local data and the profile when PostPeer profile deletion fails', async () => {
    const userId = 'postpeer-profile-delete-retry';
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setProfileId({ userId, profileId: 'profile-kept' });
    const deleteAllVideosForOwner = vi.fn(async () => undefined);
    const deleteProfile = vi.fn(async () => {
      throw new Error('PostPeer unavailable');
    });
    const app = createApp({
      socialConnectionStore,
      postPeerConnectClient: createPostPeerCleanupClient({ deleteProfile }),
      videoStorage: createTestVideoStorage(deleteAllVideosForOwner)
    });
    await createTemplateAs(app, userId);

    const response = await request(app)
      .delete('/account')
      .set('x-postdee-user-id', userId)
      .expect(503);

    expect(response.body.code).toBe('ACCOUNT_SOCIAL_CLEANUP_FAILED');
    expect(deleteProfile).toHaveBeenCalledWith({ profileId: 'profile-kept' });
    expect(deleteAllVideosForOwner).not.toHaveBeenCalled();
    const templates = await request(app)
      .get('/templates')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(templates.body.templates).toHaveLength(1);
    await expect(socialConnectionStore.getProfileId(userId)).resolves.toBe('profile-kept');
  });

  it('does not revisit a deleted PostPeer profile when a later cleanup step is retried', async () => {
    const userId = 'postpeer-profile-deleted-media-retry';
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setProfileId({ userId, profileId: 'profile-gone' });
    await socialConnectionStore.upsert({
      userId,
      platform: 'TIKTOK',
      postPeerAccountId: 'int-tiktok'
    });
    const listIntegrations = vi.fn<NonNullable<PostPeerConnectClient['listIntegrations']>>(
      async () => [{ id: 'int-tiktok', platform: 'TIKTOK' }]
    );
    const deleteProfile = vi.fn(async () => undefined);
    let mediaAttempts = 0;
    const app = createApp({
      socialConnectionStore,
      postPeerConnectClient: createPostPeerCleanupClient({ listIntegrations, deleteProfile }),
      videoStorage: createTestVideoStorage(
        vi.fn(async () => {
          mediaAttempts += 1;
          if (mediaAttempts === 1) {
            throw new Error('R2 unavailable');
          }
        })
      )
    });
    await createTemplateAs(app, userId);

    const firstResponse = await request(app)
      .delete('/account')
      .set('x-postdee-user-id', userId)
      .expect(503);
    expect(firstResponse.body.code).toBe('ACCOUNT_MEDIA_CLEANUP_FAILED');
    await expect(socialConnectionStore.getProfileId(userId)).resolves.toBeUndefined();

    await request(app).delete('/account').set('x-postdee-user-id', userId).expect(200);

    expect(listIntegrations).toHaveBeenCalledOnce();
    expect(deleteProfile).toHaveBeenCalledOnce();
    expect(mediaAttempts).toBe(2);
    const templates = await request(app)
      .get('/templates')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(templates.body.templates).toEqual([]);
  });

  it('keeps local data when PostPeer external cleanup fails', async () => {
    const userId = 'postpeer-cleanup-retry';
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setProfileId({ userId, profileId: 'profile-retry' });
    const deleteAllVideosForOwner = vi.fn(async () => undefined);
    const deleteProfile = vi.fn(async () => undefined);
    const disconnectAttempts: string[] = [];
    let app: ReturnType<typeof createApp>;
    const postPeerConnectClient = createPostPeerCleanupClient({
      listIntegrations: vi.fn<NonNullable<PostPeerConnectClient['listIntegrations']>>(async () => {
        const queue = await request(app)
          .get('/queue/jobs')
          .set('x-postdee-user-id', userId)
          .expect(200);
        expect(queue.body.jobs).toEqual([]);
        return [
          { id: 'int-fails', platform: 'TIKTOK' },
          { id: 'int-still-attempted', platform: 'YOUTUBE_SHORTS' }
        ];
      }),
      disconnectIntegration: vi.fn(async ({ integrationId }) => {
        disconnectAttempts.push(integrationId);
        if (integrationId === 'int-fails') {
          throw new Error('PostPeer unavailable');
        }
      }),
      deleteProfile
    });
    app = createApp({
      socialConnectionStore,
      postPeerConnectClient,
      videoStorage: createTestVideoStorage(deleteAllVideosForOwner)
    });
    await createPostAs(app, userId);
    await createTemplateAs(app, userId);

    const queueBefore = await request(app)
      .get('/queue/jobs')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(queueBefore.body.jobs).toHaveLength(1);

    const response = await request(app)
      .delete('/account')
      .set('x-postdee-user-id', userId)
      .expect(503);

    expect(response.body.code).toBe('ACCOUNT_SOCIAL_CLEANUP_FAILED');
    expect(disconnectAttempts).toEqual(['int-fails', 'int-still-attempted']);
    // A remaining connection must stay reachable through its profile on retry.
    expect(deleteProfile).not.toHaveBeenCalled();
    expect(deleteAllVideosForOwner).not.toHaveBeenCalled();
    const posts = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(posts.body.posts).toHaveLength(1);
    const templates = await request(app)
      .get('/templates')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(templates.body.templates).toHaveLength(1);
    await expect(socialConnectionStore.getProfileId(userId)).resolves.toBe('profile-retry');
  });

  it('does not mutate an active Firebase account without a recent sign-in', async () => {
    const userId = 'firebase-stale-auth-delete';
    const deleteAllVideosForOwner = vi.fn(async () => undefined);
    const accountIdentityDeleter = {
      deleteIdentity: vi.fn(async () => undefined)
    };
    const app = createApp({
      config: createFirebaseConfig(),
      firebaseVerifier: {
        verifyIdToken: vi.fn(async () => ({
          id: userId,
          provider: 'firebase' as const,
          authenticatedAtSeconds: Math.floor(Date.now() / 1000) - 6 * 60
        }))
      },
      videoStorage: createTestVideoStorage(deleteAllVideosForOwner),
      accountIdentityDeleter
    });
    await createTemplateWithFirebase(app);

    const response = await request(app)
      .delete('/account')
      .set('authorization', 'Bearer firebase-token')
      .expect(403);

    expect(response.body.code).toBe('ACCOUNT_REAUTHENTICATION_REQUIRED');
    expect(deleteAllVideosForOwner).not.toHaveBeenCalled();
    expect(accountIdentityDeleter.deleteIdentity).not.toHaveBeenCalled();
    const templates = await request(app)
      .get('/templates')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);
    expect(templates.body.templates).toHaveLength(1);
  });

  it('lets a previously authorized deletion finish after the identity response is lost', async () => {
    const userId = 'firebase-deleted-identity-retry';
    let identityAlreadyDeleted = false;
    const accountIdentityDeleter = {
      deleteIdentity: vi.fn()
        .mockRejectedValueOnce(new Error('Identity deletion response lost'))
        .mockResolvedValue(undefined)
    };
    const deletedIdentityVerifier = {
      verifyIdToken: vi.fn(async () => ({
        id: userId,
        provider: 'firebase' as const,
        authenticatedAtSeconds: Math.floor(Date.now() / 1000) -
          (identityAlreadyDeleted ? 30 * 60 : 0),
        identityAlreadyDeleted
      }))
    };
    const app = createApp({
      config: createFirebaseConfig(),
      firebaseVerifier: createFirebaseVerifier(userId),
      accountDeletionFirebaseVerifier: deletedIdentityVerifier,
      videoStorage: createTestVideoStorage(),
      accountIdentityDeleter
    });

    await createTemplateWithFirebase(app);
    await request(app)
      .delete('/account')
      .set('authorization', 'Bearer recent-firebase-token')
      .expect(503);
    identityAlreadyDeleted = true;

    await request(app)
      .get('/account/deletion-readiness')
      .set('authorization', 'Bearer cached-firebase-token')
      .expect(200, { status: 'ok', identityAlreadyDeleted: true });
    await request(app)
      .delete('/account')
      .set('authorization', 'Bearer cached-firebase-token')
      .expect(200, { status: 'ok' });

    expect(accountIdentityDeleter.deleteIdentity).toHaveBeenCalledWith(
      expect.objectContaining({ id: userId, identityAlreadyDeleted: true })
    );
  });

  it('fails readiness without mutating data when owner media cleanup is unsupported', async () => {
    const userId = 'firebase-media-not-ready';
    const videoStorage = createTestVideoStorage();
    videoStorage.supportsOwnerCleanup = false;
    const app = createApp({
      config: createFirebaseConfig(),
      firebaseVerifier: createFirebaseVerifier(userId),
      videoStorage,
      accountIdentityDeleter: {
        deleteIdentity: vi.fn(async () => undefined)
      }
    });
    await createTemplateWithFirebase(app);

    const response = await request(app)
      .get('/account/deletion-readiness')
      .set('authorization', 'Bearer firebase-token')
      .expect(503);

    expect(response.body.code).toBe('ACCOUNT_MEDIA_CLEANUP_UNAVAILABLE');
    const templates = await request(app)
      .get('/templates')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);
    expect(templates.body.templates).toHaveLength(1);
  });

  it('uses the authenticated user id for the production Prisma cascade', async () => {
    const deleteMany = vi.fn(async () => ({ count: 1 }));
    const app = createApp({
      prisma: withOwnerLifecycleFixture({ user: { deleteMany } }) as never,
      socialConnectionStore: createInMemorySocialConnectionStore()
    });

    await request(app)
      .delete('/account')
      .set('x-postdee-user-id', 'prisma-delete-user')
      .expect(200);

    expect(deleteMany).toHaveBeenCalledWith({
      where: { id: 'prisma-delete-user' }
    });
  });

  it('cleans account media before deleting backend data and Firebase identity', async () => {
    const userId = 'firebase-delete-order';
    const calls: string[] = [];
    const videoStorage = createTestVideoStorage(
      vi.fn(async (ownerId: string) => {
        calls.push(`media:${ownerId}`);
      })
    );
    const accountIdentityDeleter = {
      deleteIdentity: vi.fn(async () => {
        calls.push('identity');
      })
    };
    const app = createApp({
      config: createFirebaseConfig(),
      firebaseVerifier: createFirebaseVerifier(userId),
      videoStorage,
      accountIdentityDeleter
    });

    await request(app)
      .delete('/account')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);

    expect(calls).toEqual([`media:${userId}`, 'identity']);
    expect(accountIdentityDeleter.deleteIdentity).toHaveBeenCalledWith(
      expect.objectContaining({ id: userId, provider: 'firebase' })
    );
  });

  it('removes in-memory platform publish details owned by the deleted posts', async () => {
    const deleteAllForPosts = vi.fn(async () => undefined);
    const app = createApp({
      platformPublishStore: {
        recordResults: vi.fn(async () => []),
        deleteAllForPosts
      }
    });
    const createdPost = await createPostAs(app, 'seller-platform-details');

    await request(app)
      .delete('/account')
      .set('x-postdee-user-id', 'seller-platform-details')
      .expect(200);

    expect(deleteAllForPosts).toHaveBeenCalledWith([createdPost.body.post.id]);
  });

  it('keeps backend data when account media cleanup fails so deletion can be retried', async () => {
    const userId = 'firebase-media-retry';
    const deleteAllVideosForOwner = vi
      .fn<VideoStorage['deleteAllVideosForOwner']>()
      .mockRejectedValueOnce(new Error('R2 unavailable'))
      .mockResolvedValueOnce(undefined);
    const accountIdentityDeleter = {
      deleteIdentity: vi.fn(async () => undefined)
    };
    const app = createApp({
      config: createFirebaseConfig(),
      firebaseVerifier: createFirebaseVerifier(userId),
      videoStorage: createTestVideoStorage(deleteAllVideosForOwner),
      accountIdentityDeleter
    });
    await createTemplateWithFirebase(app);

    const failed = await request(app)
      .delete('/account')
      .set('authorization', 'Bearer firebase-token')
      .expect(503);
    expect(failed.body.code).toBe('ACCOUNT_MEDIA_CLEANUP_FAILED');
    expect(accountIdentityDeleter.deleteIdentity).not.toHaveBeenCalled();

    const templatesAfterFailure = await request(app)
      .get('/templates')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);
    expect(templatesAfterFailure.body.templates).toHaveLength(1);

    await request(app)
      .delete('/account')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);
    expect(accountIdentityDeleter.deleteIdentity).toHaveBeenCalledTimes(1);
  });

  it('stops managed uploads before sweeping owner objects and seals the owner after deletion', async () => {
    const calls: string[] = [];
    const managedUploadService = createManagedUploadCleanupService({
      prepareOwnerDeletion: vi.fn(async () => {
        calls.push('prepare-uploads');
      }),
      finishOwnerDeletion: vi.fn(async () => {
        calls.push('finish-uploads');
      })
    });
    const videoStorage = createTestVideoStorage(
      vi.fn(async () => {
        calls.push('delete-owner-objects');
      })
    );
    const app = createApp({ videoStorage, managedUploadService });

    await request(app)
      .delete('/account')
      .set('x-postdee-user-id', 'seller-managed-delete')
      .expect(200);

    expect(calls).toEqual([
      'prepare-uploads',
      'delete-owner-objects',
      'finish-uploads'
    ]);
  });

  it('waits for an in-flight multipart completion before deleting account data', async () => {
    const deleteAllVideosForOwner = vi.fn(async () => undefined);
    const managedUploadService = createManagedUploadCleanupService({
      prepareOwnerDeletion: vi.fn(async () => {
        throw new ManagedUploadServiceError(
          409,
          'ACCOUNT_UPLOADS_DRAINING',
          'Upload completion is still in progress.'
        );
      })
    });
    const app = createApp({
      videoStorage: createTestVideoStorage(deleteAllVideosForOwner),
      managedUploadService
    });

    await request(app)
      .delete('/account')
      .set('x-postdee-user-id', 'seller-upload-draining')
      .expect(409)
      .expect(({ body }) => {
        expect(body.code).toBe('ACCOUNT_UPLOADS_DRAINING');
      });

    expect(deleteAllVideosForOwner).not.toHaveBeenCalled();
    expect(managedUploadService.finishOwnerDeletion).not.toHaveBeenCalled();
  });

  it('returns a retryable error when Firebase identity deletion fails', async () => {
    const userId = 'firebase-identity-retry';
    const accountIdentityDeleter = {
      deleteIdentity: vi
        .fn()
        .mockRejectedValueOnce(new Error('Firebase unavailable'))
        .mockResolvedValueOnce(undefined)
    };
    const app = createApp({
      config: createFirebaseConfig(),
      firebaseVerifier: createFirebaseVerifier(userId),
      videoStorage: createTestVideoStorage(),
      accountIdentityDeleter
    });
    await createTemplateWithFirebase(app);

    const failed = await request(app)
      .delete('/account')
      .set('authorization', 'Bearer firebase-token')
      .expect(503);
    expect(failed.body.code).toBe('ACCOUNT_IDENTITY_DELETE_FAILED');

    const templatesAfterFailure = await request(app)
      .get('/templates')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);
    expect(templatesAfterFailure.body.templates).toEqual([]);

    await request(app)
      .delete('/account')
      .set('authorization', 'Bearer firebase-token')
      .expect(200);
    expect(accountIdentityDeleter.deleteIdentity).toHaveBeenCalledTimes(2);
  });
});
