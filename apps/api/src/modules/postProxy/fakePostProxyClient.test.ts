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

  it('records a created post\'s first comment and lists, pages and pins comments like PostProxy', async () => {
    let current = new Date('2026-12-18T10:00:00.000Z');
    const fake = createFakePostProxyClient({ now: () => current });
    await fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' });
    const tikTok = fake.simulateConnection({ groupId: 'grp_1', platform: 'tiktok' });
    const instagram = fake.simulateConnection({ groupId: 'grp_1', platform: 'instagram' });
    const directPost = { privacy_status: 'PUBLIC_TO_EVERYONE', disable_comment: false, first_comment: 'Hi there' };
    const tikTokPost = await fake.createPost({
      groupId: 'grp_1', body: 'b', profileIds: [tikTok.id], mediaUrls: ['https://m.test/v.mp4'],
      platforms: { tiktok: directPost }, idempotencyKey: 'k1'
    });
    // A replay records nothing more.
    await fake.createPost({
      groupId: 'grp_1', body: 'b', profileIds: [tikTok.id], mediaUrls: ['https://m.test/v.mp4'],
      platforms: { tiktok: directPost }, idempotencyKey: 'k1'
    });
    expect(fake.readComments(tikTokPost.id)).toEqual([
      { id: 'cmt_1', body: 'Hi there', status: 'published', pinned: false, providerNote: false, replies: [] }
    ]);

    current = new Date('2026-12-18T11:00:00.000Z');
    fake.addComment(tikTokPost.id, { body: 'Nice', replies: [{ body: 'Thanks' }] });
    const page = await fake.listPostComments({ postId: tikTokPost.id, profileId: tikTok.id, perPage: 1, page: 2 });
    expect(page).toMatchObject({ total: 2, page: 2, perPage: 1, comments: [{ id: 'cmt_2', status: 'synced' }] });
    expect(page.comments[0]!.replies).toEqual([{ id: 'cmt_3', body: 'Thanks', status: 'synced', providerNote: false, replies: [] }]);
    await expect(fake.listPostComments({ postId: tikTokPost.id, profileId: tikTok.id, from: '2026-12-18T10:30:00.000Z' }))
      .resolves.toMatchObject({ total: 1, comments: [{ id: 'cmt_2' }] });
    await expect(fake.listPostComments({ postId: tikTokPost.id, profileId: instagram.id })).rejects.toMatchObject({ status: 404 });

    await expect(fake.pinComment({ postId: tikTokPost.id, commentId: 'cmt_1', profileId: tikTok.id }))
      .resolves.toEqual({ accepted: true });
    expect(fake.readComments(tikTokPost.id)[0]).toMatchObject({ pinned: true });
    fake.setPinConfirms(false);
    await fake.pinComment({ postId: tikTokPost.id, commentId: 'cmt_2', profileId: tikTok.id });
    expect(fake.readComments(tikTokPost.id).map((comment) => comment.pinned)).toEqual([true, false]);
    expect(fake.commentRequests.map((request) => request.operation))
      .toEqual(['listPostComments', 'listPostComments', 'listPostComments', 'pinComment', 'pinComment']);

    fake.setFirstCommentStatus('absent');
    const instagramPost = await fake.createPost({
      groupId: 'grp_1', body: 'b', profileIds: [instagram.id], mediaUrls: ['https://m.test/v.mp4'],
      platforms: { instagram: { format: 'reel', first_comment: 'Hello' } }, idempotencyKey: 'k2'
    });
    expect(fake.readComments(instagramPost.id)).toEqual([]);
    const id = fake.addComment(instagramPost.id, { body: 'Hello', status: 'failed' });
    fake.updateComment(instagramPost.id, id, { providerNote: true });
    expect(fake.readComments(instagramPost.id)[0]).toMatchObject({ status: 'failed', providerNote: true });
    await expect(fake.pinComment({ postId: instagramPost.id, commentId: id, profileId: instagram.id }))
      .rejects.toMatchObject({ status: 405 });
    const unavailable = new PostProxyApiError({ operation: 'listPostComments', status: 503, kind: 'unavailable' });
    fake.failCommentsFor(instagramPost.id, unavailable);
    await expect(fake.listPostComments({ postId: instagramPost.id, profileId: instagram.id })).rejects.toBe(unavailable);
    fake.failCommentsFor(instagramPost.id, undefined);
    await expect(fake.listPostComments({ postId: instagramPost.id, profileId: instagram.id })).resolves.toMatchObject({ total: 1 });
  });

  it('can fail the next call once', async () => {
    const fake = createFakePostProxyClient();
    fake.failNext(new PostProxyApiError({ operation: 'createProfileGroup', status: 503, kind: 'unavailable' }));
    await expect(fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' })).rejects.toMatchObject({ retryable: true });
    await expect(fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' })).resolves.toMatchObject({ id: 'grp_1' });
    expect(fake.calls).toEqual(['createProfileGroup', 'createProfileGroup']);
  });
});
