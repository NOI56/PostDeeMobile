import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import {
  ManagedUploadServiceError,
  type ManagedUploadService
} from '../uploads/managedUploadService.js';
import { registerChannelPresetRoutes } from './channelPresetRoutes.js';
import { createChannelPresetStore, type ChannelPresetStore } from './channelPresetStore.js';

const tiktok = { platform: 'TIKTOK', connectionId: 'conn-tiktok-1', settings: { mode: 'inboxDraft' } };
const youtube = {
  platform: 'YOUTUBE_SHORTS',
  connectionId: null,
  settings: { visibility: 'public', madeForKids: false }
};
const instagram = { platform: 'INSTAGRAM_REELS', connectionId: 'conn-ig-1', settings: { shareToFeed: true } };
const facebook = { platform: 'FACEBOOK_REELS', connectionId: null, settings: { mode: 'pageDraft' } };

type App = ReturnType<typeof createApp>;

const createPreset = (app: App, userId: string, body: unknown) =>
  request(app).post('/channel-presets').set('x-postdee-user-id', userId).send(body as object);
const updatePreset = (app: App, userId: string, id: string, body: unknown) =>
  request(app).put(`/channel-presets/${id}`).set('x-postdee-user-id', userId).send(body as object);
const deletePreset = (app: App, userId: string, id: string) =>
  request(app).delete(`/channel-presets/${id}`).set('x-postdee-user-id', userId);
const listPresets = (app: App, userId: string) =>
  request(app).get('/channel-presets').set('x-postdee-user-id', userId);

const createRouterApp = (store: ChannelPresetStore, authUser?: { id: string; provider: 'mock' }) => {
  const app = express();
  app.use(express.json());
  const router = express.Router();
  registerChannelPresetRoutes(
    router,
    (_request, response, next) => {
      if (authUser) {
        response.locals.authUser = authUser;
      }
      next();
    },
    store
  );
  app.use(router);
  return app;
};

describe('channel preset routes', () => {
  it('requires authentication on every route in Firebase mode', async () => {
    const app = createApp({
      config: readServerConfig({
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-test'
      }),
      firebaseVerifier: {
        verifyIdToken: async () => ({ id: 'seller-firebase', provider: 'firebase' })
      }
    });

    await request(app).get('/channel-presets').expect(401);
    await request(app).post('/channel-presets').send({ name: 'x', channels: [tiktok] }).expect(401);
    await request(app).put('/channel-presets/preset-1').send({ name: 'x', channels: [tiktok] }).expect(401);
    await request(app).delete('/channel-presets/preset-1').expect(401);
  });

  it('answers 401 with the shared message when no user reaches the handler', async () => {
    const app = createRouterApp(createChannelPresetStore());
    const expected = { status: 'error', message: 'Authenticated user is required' };

    await request(app).get('/channel-presets').expect(401, expected);
    await request(app).post('/channel-presets').send({ name: 'x', channels: [tiktok] }).expect(401, expected);
    await request(app).put('/channel-presets/preset-1').send({ name: 'x', channels: [tiktok] }).expect(401, expected);
    await request(app).delete('/channel-presets/preset-1').expect(401, expected);
  });

  it('lists no presets with the per-account limit for a new member', async () => {
    const app = createApp();

    const response = await listPresets(app, 'seller-preset-empty').expect(200);

    expect(response.body).toEqual({ status: 'ok', presets: [], limit: 3 });
  });

  it('creates presets and lists them oldest first', async () => {
    const app = createApp();
    const userId = 'seller-preset-order';

    const first = await createPreset(app, userId, { name: '  Morning  ', channels: [tiktok, youtube] })
      .expect(201);
    const second = await createPreset(app, userId, { name: 'ร้านค้า 🎬', channels: [instagram] }).expect(201);
    const third = await createPreset(app, userId, { name: 'Pages', channels: [facebook] }).expect(201);

    expect(first.body).toEqual({
      status: 'ok',
      preset: {
        id: expect.any(String),
        name: 'Morning',
        channels: [tiktok, youtube],
        createdAt: expect.any(String),
        updatedAt: expect.any(String)
      }
    });
    expect(new Date(first.body.preset.createdAt).toISOString()).toBe(first.body.preset.createdAt);

    const list = await listPresets(app, userId).expect(200);
    expect(list.body).toEqual({
      status: 'ok',
      presets: [first.body.preset, second.body.preset, third.body.preset],
      limit: 3
    });
  });

  it("scopes presets so another member cannot list, update or delete them", async () => {
    const app = createApp();
    const created = await createPreset(app, 'seller-preset-owner', { name: 'Mine', channels: [tiktok] })
      .expect(201);
    const presetId = created.body.preset.id as string;

    const intruderList = await listPresets(app, 'seller-preset-intruder').expect(200);
    expect(intruderList.body.presets).toEqual([]);

    const update = await updatePreset(app, 'seller-preset-intruder', presetId, {
      name: 'Taken',
      channels: [youtube]
    }).expect(404);
    expect(update.body).toEqual({
      status: 'error',
      code: 'CHANNEL_PRESET_NOT_FOUND',
      message: expect.any(String)
    });

    const removal = await deletePreset(app, 'seller-preset-intruder', presetId).expect(404);
    expect(removal.body).toMatchObject({ status: 'error', code: 'CHANNEL_PRESET_NOT_FOUND' });

    const ownerList = await listPresets(app, 'seller-preset-owner').expect(200);
    expect(ownerList.body.presets).toEqual([created.body.preset]);
  });

  it('stops at three presets per member and frees a slot on delete', async () => {
    const app = createApp();
    const userId = 'seller-preset-cap';
    const ids: string[] = [];

    for (let index = 0; index < 3; index += 1) {
      const response = await createPreset(app, userId, { name: `Setup ${index + 1}`, channels: [tiktok] })
        .expect(201);
      ids.push(response.body.preset.id);
    }

    const overCap = await createPreset(app, userId, { name: 'Setup 4', channels: [tiktok] }).expect(409);
    expect(overCap.body).toEqual({
      status: 'error',
      code: 'CHANNEL_PRESET_LIMIT_REACHED',
      message: 'You can keep up to 3 channel presets.'
    });

    // Another member keeps their own three slots.
    await createPreset(app, 'seller-preset-cap-other', { name: 'First', channels: [tiktok] }).expect(201);

    await deletePreset(app, userId, ids[1]).expect(200, { status: 'ok' });
    await deletePreset(app, userId, ids[1]).expect(404);
    await createPreset(app, userId, { name: 'Setup 4', channels: [tiktok] }).expect(201);
    await createPreset(app, userId, { name: 'Setup 5', channels: [tiktok] }).expect(409);

    const list = await listPresets(app, userId).expect(200);
    expect(list.body.presets.map((preset: { name: string }) => preset.name)).toEqual([
      'Setup 1', 'Setup 3', 'Setup 4'
    ]);
  });

  it('keeps every preset of an account saved above the limit and refuses new ones until it is below three', async () => {
    // Accounts that saved up to five presets under the earlier limit keep them all.
    const store = createChannelPresetStore();
    const userId = 'seller-preset-over-limit';
    const ids: string[] = [];

    for (let index = 0; index < 5; index += 1) {
      const preset = await store.create({
        userId,
        name: `Old ${index + 1}`,
        channels: [tiktok] as never
      });
      ids.push(preset.id);
    }

    const app = createRouterApp(store, { id: userId, provider: 'mock' });

    const list = await request(app).get('/channel-presets').expect(200);
    expect(list.body.limit).toBe(3);
    expect(list.body.presets.map((preset: { name: string }) => preset.name)).toEqual([
      'Old 1', 'Old 2', 'Old 3', 'Old 4', 'Old 5'
    ]);

    const updated = await request(app)
      .put(`/channel-presets/${ids[4]}`)
      .send({ name: 'Old 5 v2', channels: [youtube] })
      .expect(200);
    expect(updated.body.preset).toMatchObject({ id: ids[4], name: 'Old 5 v2', channels: [youtube] });

    const refused = await request(app)
      .post('/channel-presets')
      .send({ name: 'New', channels: [tiktok] })
      .expect(409);
    expect(refused.body).toEqual({
      status: 'error',
      code: 'CHANNEL_PRESET_LIMIT_REACHED',
      message: 'You can keep up to 3 channel presets.'
    });

    await request(app).delete(`/channel-presets/${ids[0]}`).expect(200, { status: 'ok' });
    await request(app).delete(`/channel-presets/${ids[1]}`).expect(200, { status: 'ok' });
    // Three left: still at the limit.
    await request(app).post('/channel-presets').send({ name: 'New', channels: [tiktok] }).expect(409);

    await request(app).delete(`/channel-presets/${ids[2]}`).expect(200, { status: 'ok' });
    await request(app).post('/channel-presets').send({ name: 'New', channels: [tiktok] }).expect(201);
    await request(app).post('/channel-presets').send({ name: 'Newer', channels: [tiktok] }).expect(409);

    const after = await request(app).get('/channel-presets').expect(200);
    expect(after.body.presets.map((preset: { name: string }) => preset.name)).toEqual([
      'Old 4', 'Old 5 v2', 'New'
    ]);
  });

  it('replaces the name and channels on update and keeps the id and order', async () => {
    let current = new Date('2026-11-14T03:00:00.000Z');
    const app = createApp({ now: () => current });
    const userId = 'seller-preset-update';

    const first = await createPreset(app, userId, { name: 'Morning', channels: [tiktok, youtube] }).expect(201);
    current = new Date('2026-11-14T03:01:00.000Z');
    const second = await createPreset(app, userId, { name: 'Evening', channels: [facebook] }).expect(201);
    current = new Date('2026-11-14T03:05:00.000Z');

    const updated = await updatePreset(app, userId, first.body.preset.id, {
      name: '  Morning v2 ',
      channels: [{ ...instagram, connectionId: null }]
    }).expect(200);

    expect(updated.body).toEqual({
      status: 'ok',
      preset: {
        id: first.body.preset.id,
        name: 'Morning v2',
        channels: [{ ...instagram, connectionId: null }],
        createdAt: '2026-11-14T03:00:00.000Z',
        updatedAt: '2026-11-14T03:05:00.000Z'
      }
    });

    const list = await listPresets(app, userId).expect(200);
    expect(list.body.presets).toEqual([updated.body.preset, second.body.preset]);
  });

  it('answers 404 for an unknown preset id', async () => {
    const app = createApp();

    await updatePreset(app, 'seller-preset-missing', 'missing-id', { name: 'x', channels: [tiktok] })
      .expect(404)
      .expect(({ body }) => expect(body.code).toBe('CHANNEL_PRESET_NOT_FOUND'));
    await deletePreset(app, 'seller-preset-missing', 'missing-id')
      .expect(404)
      .expect(({ body }) => expect(body.code).toBe('CHANNEL_PRESET_NOT_FOUND'));
  });

  it.each([
    ['an empty name', { name: '', channels: [tiktok] }],
    ['a whitespace-only name', { name: '    ', channels: [tiktok] }],
    ['a 41 code point name', { name: 'ก'.repeat(41), channels: [tiktok] }],
    ['a control character in the name', { name: 'Shop\u0007', channels: [tiktok] }],
    ['zero channels', { name: 'Shop', channels: [] }],
    ['five channels', { name: 'Shop', channels: [tiktok, youtube, instagram, facebook, tiktok] }],
    ['a duplicate platform', { name: 'Shop', channels: [tiktok, tiktok] }],
    ['an unknown platform', { name: 'Shop', channels: [{ ...tiktok, platform: 'SHOPEE_VIDEO' }] }],
    ['an unknown top-level key', { name: 'Shop', channels: [tiktok], isDefault: true }],
    ['a numeric connectionId', { name: 'Shop', channels: [{ ...tiktok, connectionId: 7 }] }],
    ['a 257 character connectionId', {
      name: 'Shop',
      channels: [{ ...tiktok, connectionId: 'x'.repeat(257) }]
    }],
    ['a TikTok privacyLevel', {
      name: 'Shop',
      channels: [{ ...tiktok, settings: { mode: 'directPost', privacyLevel: 'PUBLIC_TO_EVERYONE' } }]
    }],
    ['a YouTube title', {
      name: 'Shop',
      channels: [{ ...youtube, settings: { visibility: 'public', madeForKids: false, title: 'Clip' } }]
    }],
    ['missing YouTube settings keys', {
      name: 'Shop',
      channels: [{ ...youtube, settings: { visibility: 'public' } }]
    }],
    ['a YouTube community-guidelines certification', {
      name: 'Shop',
      channels: [{
        ...youtube,
        settings: { visibility: 'public', madeForKids: false, containsSyntheticMedia: false, communityGuidelinesCertified: true }
      }]
    }],
    ['a non-boolean YouTube AI answer', {
      name: 'Shop',
      channels: [{ ...youtube, settings: { visibility: 'public', madeForKids: false, containsSyntheticMedia: 'no' } }]
    }],
    ['a non-boolean Instagram AI label', {
      name: 'Shop',
      channels: [{ ...instagram, settings: { shareToFeed: true, isAiGenerated: 'false' } }]
    }],
    ['a non-boolean Facebook AI label', {
      name: 'Shop',
      channels: [{ ...facebook, settings: { mode: 'publish', isAiGenerated: 1 } }]
    }],
    ['an Instagram AI label next to an extra key', {
      name: 'Shop',
      channels: [{ ...instagram, settings: { shareToFeed: true, isAiGenerated: false, caption: 'Clip' } }]
    }],
    ['a Facebook AI label without mode', {
      name: 'Shop',
      channels: [{ ...facebook, settings: { isAiGenerated: true } }]
    }],
    ['a TikTok AI-content label', {
      name: 'Shop',
      channels: [{ ...tiktok, settings: { mode: 'inboxDraft', isAigc: true } }]
    }],
    ['a TikTok isAiGenerated label', {
      name: 'Shop',
      channels: [{ ...tiktok, settings: { mode: 'inboxDraft', isAiGenerated: true } }]
    }],
    ['a TikTok Duet choice', {
      name: 'Shop',
      channels: [{ ...tiktok, settings: { mode: 'directPost', disableDuet: true } }]
    }],
    ['a TikTok branded-content choice', {
      name: 'Shop',
      channels: [{ ...tiktok, settings: { mode: 'directPost', brandContentToggle: true } }]
    }],
    ['an invalid Facebook mode', { name: 'Shop', channels: [{ ...facebook, settings: { mode: 'draft' } }] }]
  ])('rejects %s on create and update', async (_label, body) => {
    const app = createApp();
    const userId = 'seller-preset-invalid';
    const created = await createPreset(app, userId, { name: 'Valid', channels: [tiktok] }).expect(201);

    const createResponse = await createPreset(app, userId, body).expect(400);
    const updateResponse = await updatePreset(app, userId, created.body.preset.id, body).expect(400);

    for (const response of [createResponse, updateResponse]) {
      expect(response.body).toEqual({
        status: 'error',
        code: 'CHANNEL_PRESET_INVALID',
        message: expect.any(String)
      });
    }

    const list = await listPresets(app, userId).expect(200);
    expect(list.body.presets).toEqual([created.body.preset]);
  });

  it('accepts a 40 code point Thai or emoji name and null optional choices', async () => {
    const app = createApp();
    const userId = 'seller-preset-unicode';

    const thai = await createPreset(app, userId, {
      name: 'ก'.repeat(40),
      channels: [{ ...youtube, settings: { visibility: 'private', madeForKids: null } }]
    }).expect(201);
    const emoji = await createPreset(app, userId, {
      name: '😀'.repeat(40),
      channels: [{ ...facebook, settings: { mode: null } }]
    }).expect(201);

    expect(thai.body.preset.name).toBe('ก'.repeat(40));
    expect(thai.body.preset.channels[0].settings).toEqual({ visibility: 'private', madeForKids: null });
    expect(emoji.body.preset.name).toBe('😀'.repeat(40));
    expect(emoji.body.preset.channels[0].settings).toEqual({ mode: null });
  });

  it('stores the YouTube AI answer when sent and echoes exactly the stored keys', async () => {
    const app = createApp();
    const userId = 'seller-preset-youtube-ai';
    const withAnswer = { ...youtube, settings: { visibility: 'unlisted', madeForKids: false, containsSyntheticMedia: true } };

    const created = await createPreset(app, userId, { name: 'AI clips', channels: [withAnswer] }).expect(201);
    expect(created.body.preset.channels).toEqual([withAnswer]);
    expect((await listPresets(app, userId).expect(200)).body.presets[0].channels).toEqual([withAnswer]);

    // An older app build saves the two-key shape; the answer is not invented.
    const older = await updatePreset(app, userId, created.body.preset.id, { name: 'AI clips', channels: [youtube] }).expect(200);
    expect(older.body.preset.channels).toEqual([youtube]);
    expect(Object.keys(older.body.preset.channels[0].settings)).toEqual(['visibility', 'madeForKids']);

    const unanswered = { ...youtube, settings: { ...youtube.settings, containsSyntheticMedia: null } };
    const cleared = await updatePreset(app, userId, created.body.preset.id, { name: 'AI clips', channels: [unanswered] }).expect(200);
    expect(cleared.body.preset.channels).toEqual([unanswered]);
  });

  it('stores the Instagram and Facebook AI labels when sent and echoes exactly the stored keys', async () => {
    const app = createApp();
    const userId = 'seller-preset-meta-ai';
    const instagramWithLabel = { ...instagram, settings: { shareToFeed: false, isAiGenerated: true } };
    const facebookWithLabel = { ...facebook, settings: { mode: 'publish', isAiGenerated: false } };

    const created = await createPreset(app, userId, {
      name: 'Meta AI',
      channels: [instagramWithLabel, facebookWithLabel]
    }).expect(201);
    expect(created.body.preset.channels).toEqual([instagramWithLabel, facebookWithLabel]);
    expect((await listPresets(app, userId).expect(200)).body.presets[0].channels)
      .toEqual([instagramWithLabel, facebookWithLabel]);

    // An older app build saves the one-key shapes; the label is not invented.
    const older = await updatePreset(app, userId, created.body.preset.id, {
      name: 'Meta AI',
      channels: [instagram, facebook]
    }).expect(200);
    expect(older.body.preset.channels).toEqual([instagram, facebook]);
    expect(Object.keys(older.body.preset.channels[0].settings)).toEqual(['shareToFeed']);
    expect(Object.keys(older.body.preset.channels[1].settings)).toEqual(['mode']);
    expect(Object.keys((await listPresets(app, userId).expect(200)).body.presets[0].channels[0].settings))
      .toEqual(['shareToFeed']);

    const unanswered = [
      { ...instagram, settings: { ...instagram.settings, isAiGenerated: null } },
      { ...facebook, settings: { mode: null, isAiGenerated: null } }
    ];
    const cleared = await updatePreset(app, userId, created.body.preset.id, {
      name: 'Meta AI',
      channels: unanswered
    }).expect(200);
    expect(cleared.body.preset.channels).toEqual(unanswered);
  });

  it('blocks preset writes after the account deletion barrier is set', async () => {
    const assertOwnerActive = vi.fn(async () => {
      throw new ManagedUploadServiceError(409, 'ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress.');
    });
    const app = createApp({
      managedUploadService: {
        assertOwnerActive,
        prepareOwnerDeletion: vi.fn(async () => undefined),
        finishOwnerDeletion: vi.fn(async () => undefined)
      } as unknown as ManagedUploadService
    });

    await createPreset(app, 'seller-preset-deleting', { name: 'Late', channels: [tiktok] })
      .expect(409)
      .expect(({ body }) => expect(body.code).toBe('ACCOUNT_DELETION_IN_PROGRESS'));
    await updatePreset(app, 'seller-preset-deleting', 'preset-1', { name: 'Late', channels: [tiktok] })
      .expect(409)
      .expect(({ body }) => expect(body.code).toBe('ACCOUNT_DELETION_IN_PROGRESS'));
    expect(assertOwnerActive).toHaveBeenCalledWith('seller-preset-deleting');
  });

  it('creates the member record before saving the first preset', async () => {
    const store = createChannelPresetStore();
    const ensure = vi.fn(async () => undefined);
    const app = express();
    app.use(express.json());
    const router = express.Router();
    registerChannelPresetRoutes(
      router,
      (_request, response, next) => {
        response.locals.authUser = { id: 'seller-preset-ensure', provider: 'mock' };
        next();
      },
      store,
      { ensure } as never
    );
    app.use(router);

    await request(app).post('/channel-presets').send({ name: 'First', channels: [tiktok] }).expect(201);

    expect(ensure).toHaveBeenCalledWith({ id: 'seller-preset-ensure', provider: 'mock' });
    expect(await store.count({ userId: 'seller-preset-ensure' })).toBe(1);
  });

  it('supports async repositories', async () => {
    const preset = {
      id: 'preset-1',
      name: 'Async',
      channels: [tiktok],
      createdAt: '2026-11-14T00:00:00.000Z',
      updatedAt: '2026-11-14T00:00:00.000Z'
    };
    const asyncStore = {
      list: async () => [preset],
      count: async () => 1,
      create: async () => preset,
      update: async () => undefined,
      remove: async () => false
    } as unknown as ChannelPresetStore;
    const app = createRouterApp(asyncStore, { id: 'async-preset-user', provider: 'mock' });

    await request(app).get('/channel-presets').expect(200, { status: 'ok', presets: [preset], limit: 3 });
  });
});

describe('channel preset memory store', () => {
  it('removes only the given member on deleteAllForUser', async () => {
    const store = createChannelPresetStore();
    await store.create({ userId: 'member-a', name: 'A1', channels: [tiktok] as never });
    await store.create({ userId: 'member-a', name: 'A2', channels: [youtube] as never });
    await store.create({ userId: 'member-b', name: 'B1', channels: [tiktok] as never });

    await store.deleteAllForUser?.('member-a');

    expect(await store.list({ userId: 'member-a' })).toEqual([]);
    expect(await store.count({ userId: 'member-a' })).toBe(0);
    expect((await store.list({ userId: 'member-b' })).map((preset) => preset.name)).toEqual(['B1']);
  });

  it('returns copies so callers cannot change stored channels', async () => {
    const store = createChannelPresetStore();
    const created = await store.create({ userId: 'member-a', name: 'A1', channels: [{ ...tiktok }] as never });

    (created.channels[0] as { connectionId: string | null }).connectionId = 'tampered';

    expect((await store.list({ userId: 'member-a' }))[0].channels[0].connectionId).toBe('conn-tiktok-1');
  });
});
