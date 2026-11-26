import { describe, expect, it } from 'vitest';

import { createFakeTikTokClient } from './fakeTikTokClient.js';
import { TikTokApiError } from './tikTokClient.js';

const postInfo = {
  title: 'Hello',
  privacyLevel: 'SELF_ONLY' as const,
  disableComment: false,
  disableDuet: false,
  disableStitch: false,
  brandContentToggle: false,
  brandOrganicToggle: false,
  isAigc: false
};

describe('fake TikTok client', () => {
  it('connects, rotates refresh tokens once, and revokes', async () => {
    const tiktok = createFakeTikTokClient();
    const { code } = tiktok.authorize({ openId: 'open-1', displayName: 'Mina' });
    const tokens = await tiktok.exchangeCode({ code });
    await expect(tiktok.exchangeCode({ code })).rejects.toMatchObject({ kind: 'auth', code: 'invalid_grant' });
    await expect(tiktok.getUserInfo(tokens.accessToken)).resolves.toMatchObject({ openId: 'open-1', displayName: 'Mina' });

    const refreshed = await tiktok.refreshAccessToken(tokens.refreshToken);
    expect(refreshed.refreshToken).not.toBe(tokens.refreshToken);
    await expect(tiktok.refreshAccessToken(tokens.refreshToken)).rejects.toMatchObject({ kind: 'auth' });

    await tiktok.revokeAccessToken(refreshed.accessToken);
    expect(tiktok.isRevoked(refreshed.accessToken)).toBe(true);
    await expect(tiktok.getUserInfo(refreshed.accessToken)).rejects.toMatchObject({ code: 'access_token_invalid' });
    await expect(tiktok.refreshAccessToken(refreshed.refreshToken)).rejects.toMatchObject({ kind: 'auth' });
  });

  it('publishes only to offered privacy levels and reports status changes', async () => {
    const tiktok = createFakeTikTokClient();
    const { code } = tiktok.authorize({ openId: 'open-1' });
    const { accessToken } = await tiktok.exchangeCode({ code });
    await expect(tiktok.initDirectPost({
      accessToken,
      postInfo: { ...postInfo, privacyLevel: 'PUBLIC_TO_EVERYONE' },
      source: { kind: 'PULL_FROM_URL', videoUrl: 'https://postdee.link/m/x' }
    })).rejects.toMatchObject({ code: 'privacy_level_option_mismatch' });

    const { publishId } = await tiktok.initDirectPost({
      accessToken, postInfo, source: { kind: 'PULL_FROM_URL', videoUrl: 'https://postdee.link/m/x' }
    });
    await expect(tiktok.fetchPublishStatus({ accessToken, publishId })).resolves.toMatchObject({ status: 'PROCESSING_DOWNLOAD' });
    tiktok.setPublishStatus(publishId, { status: 'PUBLISH_COMPLETE', publicPostIds: ['7711223900419460360'] });
    await expect(tiktok.fetchPublishStatus({ accessToken, publishId }))
      .resolves.toEqual({ status: 'PUBLISH_COMPLETE', failReason: null, publicPostIds: ['7711223900419460360'] });
    expect(tiktok.readPublish(publishId)).toMatchObject({ openId: 'open-1', kind: 'direct', postInfo });
  });

  it('enforces scopes, expiry and injected failures', async () => {
    const tiktok = createFakeTikTokClient();
    const { code } = tiktok.authorize({ openId: 'open-1', scopes: ['user.info.basic'] });
    const { accessToken } = await tiktok.exchangeCode({ code });
    await expect(tiktok.queryCreatorInfo(accessToken)).rejects.toMatchObject({ kind: 'scope' });
    await expect(tiktok.initInboxUpload({ accessToken, source: { kind: 'PULL_FROM_URL', videoUrl: 'https://postdee.link/m/x' } }))
      .rejects.toMatchObject({ kind: 'scope' });

    tiktok.expireAccessToken(accessToken);
    await expect(tiktok.getUserInfo(accessToken)).rejects.toMatchObject({ kind: 'auth' });

    const failure = new TikTokApiError({ operation: 'getUserInfo', status: 503, kind: 'unavailable' });
    tiktok.failNext(failure);
    await expect(tiktok.getUserInfo(accessToken)).rejects.toBe(failure);
    expect(tiktok.calls).toEqual(['exchangeCode', 'queryCreatorInfo', 'initInboxUpload', 'getUserInfo', 'getUserInfo']);
  });
});
