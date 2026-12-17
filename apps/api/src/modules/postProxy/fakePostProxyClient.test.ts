import { describe, expect, it } from 'vitest';

import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyApiError } from './postProxyClient.js';

describe('createFakePostProxyClient', () => {
  it('runs a connect-and-post flow with deterministic ids and replayed idempotency keys', async () => {
    const fake = createFakePostProxyClient();
    const group = await fake.createProfileGroup({ name: 'PostDee user v3-abc-s1', idempotencyKey: 'g1' });
    expect(group).toEqual({ id: 'grp_1', name: 'PostDee user v3-abc-s1', profilesCount: 0 });
    await expect(fake.createProfileGroup({ name: 'again', idempotencyKey: 'g1' })).resolves.toEqual(group);

    await expect(fake.initializeConnection({ groupId: 'grp_1', platform: 'tiktok', redirectUrl: 'https://api.test/r' }))
      .resolves.toEqual({ url: 'https://app.postproxy.dev/connect/grp_1/tiktok' });
    const profile = fake.simulateConnection({ groupId: 'grp_1', platform: 'tiktok', platformId: 'tt-1' });
    expect(profile).toMatchObject({ id: 'prof_1', status: 'active', profileGroupId: 'grp_1' });
    expect(() => fake.simulateConnection({ groupId: 'grp_1', platform: 'tiktok', platformId: 'tt-2' }))
      .toThrow(PostProxyApiError);
    await expect(fake.listProfiles({ groupId: 'grp_1' })).resolves.toHaveLength(1);
    await expect(fake.getProfileGroup('grp_1')).resolves.toMatchObject({ profilesCount: 1 });

    const input = {
      groupId: 'grp_1', body: 'Hello', scheduledAt: '2026-11-23T00:00:00.000Z',
      profileIds: ['prof_1'], mediaUrls: ['https://media.test/v.mp4'], idempotencyKey: 'post-a:TIKTOK'
    };
    const post = await fake.createPost(input);
    expect(post).toMatchObject({ id: 'post_1', status: 'scheduled', platforms: [{ platform: 'tiktok', status: 'processing' }] });
    await expect(fake.createPost(input)).resolves.toEqual(post);

    fake.setPlatformResult('post_1', { platform: 'tiktok', status: 'published', permalink: 'https://tiktok.test/v/1' });
    await expect(fake.getPost('post_1', { groupId: 'grp_1' })).resolves.toMatchObject({
      status: 'processed',
      platforms: [{ status: 'published', permalink: 'https://tiktok.test/v/1' }]
    });
    await expect(fake.getPost('post_1', { groupId: 'grp_9' })).rejects.toMatchObject({ kind: 'not_found' });
  });

  it('reports not_found paths and cascades group deletion', async () => {
    const fake = createFakePostProxyClient();
    await fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' });
    const profile = fake.simulateConnection({ groupId: 'grp_1', platform: 'facebook' });
    fake.setPlacements(profile.id, [{ id: 'page_1', name: 'Shop', avatarUrl: null }]);
    await expect(fake.listPlacements(profile.id)).resolves.toEqual([{ id: 'page_1', name: 'Shop', avatarUrl: null }]);

    await expect(fake.deletePost('post_404')).resolves.toBe('not_found');
    await expect(fake.deleteProfileGroup('grp_1')).resolves.toBe('deleted');
    await expect(fake.deleteProfileGroup('grp_1')).resolves.toBe('not_found');
    await expect(fake.getProfile(profile.id)).rejects.toMatchObject({ kind: 'not_found' });
    await expect(fake.deleteProfile(profile.id)).resolves.toBe('not_found');
    await expect(fake.createPost({
      groupId: 'grp_1', body: 'x', profileIds: [profile.id], mediaUrls: [], idempotencyKey: 'k'
    })).rejects.toMatchObject({ kind: 'not_found' });
  });

  // PostProxy's optional first_comment (2026-12-17): Instagram reel format
  // up to 2,196 characters, Facebook Reel; PostProxy posts it after the Reel.
  it('records a first comment and keeps it when only the caption or time change', async () => {
    const fake = createFakePostProxyClient();
    await fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' });
    fake.simulateConnection({ groupId: 'grp_1', platform: 'instagram', platformId: 'ig-1' });
    const create = (firstComment: unknown, key: string) => fake.createPost({
      groupId: 'grp_1', body: 'Hello', scheduledAt: '2026-11-23T00:00:00.000Z', profileIds: ['prof_1'],
      mediaUrls: ['https://media.test/v.mp4'], idempotencyKey: key,
      platforms: { instagram: { format: 'reel', share_to_feed: true, first_comment: firstComment } }
    });
    const post = await create('x'.repeat(2196), 'a');
    await fake.updatePost(post.id, { body: 'Edited', scheduledAt: '2026-11-24T00:00:00.000Z' });
    expect(fake.readPostInput(post.id)).toEqual({
      body: 'Edited', scheduledAt: '2026-11-24T00:00:00.000Z',
      platforms: { instagram: { format: 'reel', share_to_feed: true, first_comment: 'x'.repeat(2196) } }
    });
    for (const refused of ['x'.repeat(2197), 99, null]) {
      await expect(create(refused, `refused-${String(refused).length}`)).rejects.toMatchObject({ kind: 'validation' });
    }
  });

  // Round 3 (2026-12-17): TikTok up to 150 characters on a Direct Post with
  // comments allowed, Threads up to 500, YouTube up to 10,000.
  it('holds TikTok, Threads and YouTube first comments to their limits', async () => {
    const fake = createFakePostProxyClient();
    await fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' });
    const profiles = Object.fromEntries((['tiktok', 'threads', 'youtube'] as const).map((platform) =>
      [platform, fake.simulateConnection({ groupId: 'grp_1', platform, platformId: `${platform}-1` }).id]));
    let key = 0;
    const create = (platform: 'tiktok' | 'threads' | 'youtube', values: Record<string, unknown>) => fake.createPost({
      groupId: 'grp_1', body: 'Hello', scheduledAt: '2099-01-01T00:00:00.000Z', profileIds: [profiles[platform]!],
      mediaUrls: ['https://media.test/v.mp4'], idempotencyKey: `k${++key}`, platforms: { [platform]: values }
    });
    const directPost = { privacy_status: 'PUBLIC_TO_EVERYONE', disable_comment: false };
    await expect(create('tiktok', { ...directPost, first_comment: 'x'.repeat(150) })).resolves.toBeDefined();
    await expect(create('threads', { first_comment: 'x'.repeat(500) })).resolves.toBeDefined();
    const youtube = await create('youtube', { title: 'T', first_comment: 'x'.repeat(10_000) });
    // An update merges each platform's parameters: the comment stays.
    await fake.updatePost(youtube.id, { body: 'Edited', platforms: { youtube: { title: 'New title' } } });
    expect(fake.readPostInput(youtube.id)?.platforms).toEqual({
      youtube: { title: 'New title', first_comment: 'x'.repeat(10_000) }
    });
    for (const [platform, values] of [
      ['tiktok', { ...directPost, first_comment: 'x'.repeat(151) }],
      ['tiktok', { ...directPost, disable_comment: true, first_comment: 'a' }],
      ['tiktok', { privacy_status: 'PUBLIC_TO_EVERYONE', first_comment: 'a' }],
      ['tiktok', { upload_as_draft: true, first_comment: 'a' }],
      ['threads', { first_comment: 'x'.repeat(501) }],
      ['youtube', { title: 'T', first_comment: 'x'.repeat(10_001) }]
    ] as const) {
      await expect(create(platform, values)).rejects.toMatchObject({ kind: 'validation' });
    }
  });

  it('can fail the next call once', async () => {
    const fake = createFakePostProxyClient();
    fake.failNext(new PostProxyApiError({ operation: 'createProfileGroup', status: 503, kind: 'unavailable' }));
    await expect(fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' })).rejects.toMatchObject({ retryable: true });
    await expect(fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' })).resolves.toMatchObject({ id: 'grp_1' });
    expect(fake.calls).toEqual(['createProfileGroup', 'createProfileGroup']);
  });
});
