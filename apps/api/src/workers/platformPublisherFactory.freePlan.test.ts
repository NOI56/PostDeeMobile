import { afterEach, describe, expect, it, vi } from 'vitest';

import { readServerConfig } from '../config/env.js';
import {
  SocialAccountReconnectRequiredError,
  createInMemorySocialConnectionStore
} from '../modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from '../modules/storage/videoStorage.js';
import { createPlatformPublisherFromConfig } from './platformPublisherFactory.js';

// SOCIAL_FREE_PLAN_PUBLISHER=postpeer: the due-post loop sends free members'
// PostPeer posts, so postproxy mode builds the PostPeer publisher.
const videoStorage: VideoStorage = {
  createUpload: async () => { throw new Error('not used'); },
  createDownloadAccess: async (videoS3Key) => ({
    videoS3Key, storageProvider: 'r2', accessType: 'signed-url',
    downloadUrl: `https://r2.test/signed/${encodeURIComponent(videoS3Key)}`
  }),
  deleteVideo: async () => undefined,
  deleteAllVideosForOwner: async () => undefined
};

const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test',
  POSTPEER_API_KEY: 'pp-key'
};

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('platform publisher with the free plan on PostPeer', () => {
  it('stays disabled in postproxy mode with the switch off', async () => {
    for (const env of [postProxyEnv, { ...postProxyEnv, SOCIAL_FREE_PLAN_PUBLISHER: 'off' }]) {
      const publisher = createPlatformPublisherFromConfig({ config: readServerConfig(env), videoStorage });
      await expect(publisher.publish({ postId: 'p1', platform: 'TIKTOK' })).rejects.toThrow(/disabled for this environment/i);
    }
  });

  it('publishes PostPeer rows through PostPeer and never sends a PostProxy row', async () => {
    const calls: unknown[] = [];
    vi.stubGlobal('fetch', async (_url: string, init: RequestInit) => {
      calls.push(JSON.parse(init.body as string));
      return { ok: true, status: 200, json: async () => ({ externalPostId: 'pp-123' }) };
    });
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.upsert({ userId: 'free', platform: 'TIKTOK', postPeerAccountId: 'acct-free-tiktok' });
    await socialConnectionStore.upsert({
      userId: 'paid', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: 'prof_1', externalAccountId: 'tt-1'
    });
    const publisher = createPlatformPublisherFromConfig({
      config: readServerConfig({ ...postProxyEnv, SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer' }),
      videoStorage,
      socialConnectionStore
    });

    await publisher.publish({ userId: 'free', postId: 'post-1', videoS3Key: 'uploads/free/clip.mp4', platform: 'TIKTOK' });
    expect(calls[0]).toMatchObject({ platforms: [{ platform: 'tiktok', accountId: 'acct-free-tiktok' }] });
    await expect(publisher.publish({
      userId: 'paid', postId: 'post-2', videoS3Key: 'uploads/paid/clip.mp4', platform: 'TIKTOK'
    })).rejects.toBeInstanceOf(SocialAccountReconnectRequiredError);
    expect(calls).toHaveLength(1);
  });
});
