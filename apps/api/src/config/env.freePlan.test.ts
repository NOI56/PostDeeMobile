import { describe, expect, it } from 'vitest';

import { readServerConfig } from './env.js';

// SOCIAL_FREE_PLAN_PUBLISHER and POSTPEER_TIKTOK_APP_ID (free plan on
// PostPeer, paid plans on PostProxy).
const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test'
};

describe('SOCIAL_FREE_PLAN_PUBLISHER', () => {
  it('is off unless set, and accepts off or postpeer', () => {
    expect(readServerConfig({}).socialFreePlanPublisher).toBeUndefined();
    expect(readServerConfig(postProxyEnv).socialFreePlanPublisher).toBeUndefined();
    expect(readServerConfig({ SOCIAL_FREE_PLAN_PUBLISHER: 'off' }).socialFreePlanPublisher).toBe('off');
    expect(readServerConfig({
      ...postProxyEnv, POSTPEER_API_KEY: 'postpeer-test-key', SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer'
    }).socialFreePlanPublisher).toBe('postpeer');
    expect(() => readServerConfig({ SOCIAL_FREE_PLAN_PUBLISHER: 'yes' }))
      .toThrow('SOCIAL_FREE_PLAN_PUBLISHER must be off or postpeer');
  });

  it('needs SOCIAL_PUBLISHER=postproxy and a PostPeer key', () => {
    for (const publisher of ['mock', 'disabled', 'postpeer']) {
      expect(() => readServerConfig({
        SOCIAL_PUBLISHER: publisher, POSTPEER_API_KEY: 'postpeer-test-key', SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer'
      })).toThrow('SOCIAL_FREE_PLAN_PUBLISHER=postpeer requires SOCIAL_PUBLISHER=postproxy');
    }
    expect(() => readServerConfig({ ...postProxyEnv, SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer' }))
      .toThrow('SOCIAL_FREE_PLAN_PUBLISHER=postpeer requires POSTPEER_API_KEY');
    expect(() => readServerConfig({ ...postProxyEnv, POSTPEER_API_KEY: '   ', SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer' }))
      .toThrow('SOCIAL_FREE_PLAN_PUBLISHER=postpeer requires POSTPEER_API_KEY');
    // Off never needs either.
    expect(() => readServerConfig({ SOCIAL_FREE_PLAN_PUBLISHER: 'off' })).not.toThrow();
  });

  it('cannot be combined with direct TikTok', () => {
    expect(() => readServerConfig({
      ...postProxyEnv, POSTPEER_API_KEY: 'postpeer-test-key', SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer',
      TIKTOK_PUBLISHER: 'direct', TIKTOK_CLIENT_KEY: 'key', TIKTOK_CLIENT_SECRET: 'secret',
      TIKTOK_TOKEN_KEY: Buffer.alloc(32, 7).toString('base64'),
      TIKTOK_REDIRECT_URI: 'https://api.postdee.test/social-connections/tiktok/callback'
    })).toThrow('SOCIAL_FREE_PLAN_PUBLISHER=postpeer cannot be used with TIKTOK_PUBLISHER=direct');
  });
});

describe('POSTPEER_TIKTOK_APP_ID', () => {
  it('is optional and must be one printable token', () => {
    expect(readServerConfig({}).postPeerTikTokAppId).toBeUndefined();
    expect(readServerConfig({ POSTPEER_TIKTOK_APP_ID: ' app_123-abc ' }).postPeerTikTokAppId).toBe('app_123-abc');
    for (const value of ['app 1', 'app\u0000', 'x'.repeat(257)]) {
      expect(() => readServerConfig({ POSTPEER_TIKTOK_APP_ID: value }))
        .toThrow('POSTPEER_TIKTOK_APP_ID must be a PostPeer app id without spaces');
    }
  });
});
