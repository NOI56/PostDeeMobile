import { describe, expect, it, vi } from 'vitest';

import { createPostPeerConnectClient } from './postPeerConnectClient.js';

// POSTPEER_TIKTOK_APP_ID: PostPeer BYOK picks the TikTok app per connection
// with `GET /v1/connect/{platform}?appId=`.
describe('PostPeer connect URL app id', () => {
  const createClient = () => {
    const fetchImpl = vi.fn().mockResolvedValue({
      ok: true, status: 200, json: async () => ({ url: 'https://www.tiktok.com/auth?x=1' })
    });
    return {
      fetchImpl,
      client: createPostPeerConnectClient({ apiKey: 'pp-key', baseUrl: 'https://api.postpeer.test', fetchImpl })
    };
  };

  it('adds the encoded appId after the profile and return URI', async () => {
    const { client, fetchImpl } = createClient();
    await expect(client.createConnectUrl({
      platform: 'TIKTOK', profileId: 'profile-1', redirectUri: 'postdee-staging://social-connect/return', appId: 'app 1&x'
    })).resolves.toEqual({ connectUrl: 'https://www.tiktok.com/auth?x=1' });
    expect(fetchImpl).toHaveBeenCalledWith(
      'https://api.postpeer.test/v1/connect/tiktok?profileId=profile-1' +
        `&redirectUri=${encodeURIComponent('postdee-staging://social-connect/return')}&appId=app%201%26x`,
      { method: 'GET', headers: { 'x-access-key': 'pp-key' } }
    );
  });

  it('sends no appId when none is given', async () => {
    const { client, fetchImpl } = createClient();
    await client.createConnectUrl({ platform: 'TIKTOK', profileId: 'profile-1' });
    expect(fetchImpl).toHaveBeenCalledWith(
      'https://api.postpeer.test/v1/connect/tiktok?profileId=profile-1',
      { method: 'GET', headers: { 'x-access-key': 'pp-key' } }
    );
  });
});
