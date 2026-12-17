import { describe, expect, it, vi } from 'vitest';

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import type { PlatformSettings, TikTokDirectPostSettings } from '../posts/platformSettings.js';
import { createPostStore, type Platform } from '../posts/postStore.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyPlatform } from './postProxyClient.js';
import {
  maxFirstCommentPinRequests,
  normalizeCommentText,
  readFirstCommentGapMs
} from './postProxyFirstCommentChecks.js';
import { createPostProxyPublishing } from './postProxyPublishing.js';
import type { PostProxyWebhookEvent } from './postProxyWebhookRoutes.js';

vi.mock('../../monitoring/sentryMonitoring.js', async (importOriginal) => ({
  ...await importOriginal<typeof import('../../monitoring/sentryMonitoring.js')>(),
  reportMonitoringError: vi.fn()
}));

// Automatic first comment checks (2026-12-18): once a PostProxy row with a
// first comment is PUBLISHED, PostDee looks for the comment through
// PostProxy's comments list, pins it on TikTok, and pushes the member once
// when it did not go up or could not be found.
const startedAt = '2026-12-18T10:00:00.000Z';
const seller = 'seller';
const minute = 60_000;
const hour = 60 * minute;
const far = '2027-01-31T00:00:00.000Z';
const firstComment = 'Price 99, DM us';

const slugs: Record<string, PostProxyPlatform> = {
  TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
};

const tikTokDirect = (overrides: Partial<TikTokDirectPostSettings> = {}): TikTokDirectPostSettings => ({
  publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE',
  disableComment: false, disableDuet: true, disableStitch: false,
  brandContentToggle: false, brandOrganicToggle: true, isAigc: true,
  videoDurationSeconds: 42, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
  creatorInfoRevision: 'a'.repeat(64), ...overrides
});

// Every automatic platform with the post's first comment.
const withComment = (text: string | undefined = firstComment): PlatformSettings => ({
  TIKTOK: tikTokDirect(text ? { firstComment: text } as Partial<TikTokDirectPostSettings> : {}),
  YOUTUBE_SHORTS: {
    title: 'My short', visibility: 'public', madeForKids: false, containsSyntheticMedia: false,
    ...(text ? { firstComment: text } : {})
  },
  INSTAGRAM_REELS: { shareToFeed: true, ...(text ? { firstComment: text } : {}) },
  FACEBOOK_REELS: { publishMode: 'PUBLISH', ...(text ? { firstComment: text } : {}) },
  THREADS: { ...(text ? { firstComment: text } : {}) }
});

const event = (type: string, object: Record<string, unknown>, id = `whevt_${type}_${String(object.post_id)}`):
  PostProxyWebhookEvent => ({ id, type, data: { object } });

const createHarness = async (platforms: Platform[] = ['INSTAGRAM_REELS', 'TIKTOK']) => {
  vi.mocked(reportMonitoringError).mockClear();
  let current = new Date(startedAt);
  const now = () => current;
  const advance = (ms: number) => { current = new Date(current.getTime() + ms); };
  const setNow = (iso: string) => { current = new Date(iso); };
  const fake = createFakePostProxyClient({ now });
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const notifyFirstComment = vi.fn(async () => undefined);
  const onPauseStarted = vi.fn();

  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'group-1' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  const profiles: Partial<Record<Platform, string>> = {};
  for (const platform of platforms) {
    const slug = slugs[platform]!;
    const profile = fake.simulateConnection({ groupId: group.id, platform: slug, platformId: `${slug}-1` });
    profiles[platform] = profile.id;
    await socialConnectionStore.upsert({
      userId: seller, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: platform === 'FACEBOOK_REELS' ? 'page-1' : `${slug}-1`,
      ...(platform === 'FACEBOOK_REELS' ? { providerPlacementId: 'page-1' } : {})
    });
  }

  const publishing = createPostProxyPublishing({
    client: fake,
    postStore,
    platformPublishStore,
    socialConnectionStore,
    resolveMediaUrl: async (key: string) => `https://r2.example/${key}?signature=1`,
    notifier: { notifyPublishResult: vi.fn(async () => undefined) },
    assertOwnerActive: async () => undefined,
    runWithOwnerLifetime: async (_ownerId, operation) => operation(),
    tikTokDirectPostEnabled: true,
    onPauseStarted,
    notifyFirstComment,
    now
  });

  // Creates the post, hands it to PostProxy and publishes every platform
  // through the webhook (published at the current time).
  const publishPost = async ({ postPlatforms = platforms, settings = withComment() }: {
    postPlatforms?: Platform[]; settings?: PlatformSettings;
  } = {}) => {
    const connections = await socialConnectionStore.listConnections({ userId: seller });
    const result = await postStore.createWithinMonthlyLimit({
      userId: seller, caption: 'Shared caption', videoS3Key: `uploads/${seller}/clip/video.mp4`,
      platforms: postPlatforms,
      platformSettings: Object.fromEntries(postPlatforms.map((platform) => [platform, settings[platform]])),
      platformTargets: Object.fromEntries(postPlatforms.map((platform) => [
        platform, buildPlatformTarget(connections.find((connection) => connection.platform === platform)!)
      ])),
      publishProvider: 'POSTPROXY', monthlyPostUnitLimit: 100, now: now().toISOString()
    });
    if (!result.ok) throw new Error('post not created');
    const postId = result.post.id;
    await platformPublishStore.provider.ensurePending({
      postId, userId: seller, platforms: postPlatforms, nextAttemptAt: now().toISOString(), dueAt: now().toISOString()
    });
    await publishing.sendOutboxOnce();
    const remoteIds: Partial<Record<Platform, string>> = {};
    for (const row of await platformPublishStore.provider.listForPost(postId)) {
      if (!row.providerPostId) throw new Error(`${row.platform} was not handed over`);
      remoteIds[row.platform] = row.providerPostId;
      const slug = slugs[row.platform]!;
      fake.setPlatformResult(row.providerPostId, { platform: slug, status: 'published', permalink: `https://${slug}.test/p/1` });
      await publishing.webhookHandlers['platform_post.published']!(event('platform_post.published', {
        post_id: row.providerPostId, platform: slug, platform_id: `${slug}-video-1`
      }));
    }
    return { postId, remoteIds };
  };

  const stateOf = async (postId: string, platform: Platform) =>
    (await platformPublishStore.listForPostIds([postId])).find((row) => row.platform === platform)?.firstCommentState;
  const dueOf = async (postId: string, platform: Platform) =>
    (await platformPublishStore.firstComment.listDue({ now: far, limit: 100 }))
      .find((row) => row.postId === postId && row.platform === platform);
  const runChecks = () => publishing.checkFirstCommentsOnce();
  const listCalls = () => fake.commentRequests.filter((request) => request.operation === 'listPostComments');
  const pinCalls = () => fake.commentRequests.filter((request) => request.operation === 'pinComment');
  // Runs the next check of the row (time moves to it); undefined once none is due.
  const runNextCheck = async (postId: string, platform: Platform) => {
    const due = await dueOf(postId, platform);
    if (!due) return undefined;
    setNow(due.checkAt);
    await runChecks();
    return due.checkAt;
  };

  return {
    fake, postStore, platformPublishStore, publishing, notifyFirstComment, onPauseStarted, profiles,
    now, advance, setNow, publishPost, stateOf, dueOf, runChecks, runNextCheck, listCalls, pinCalls
  };
};

const minutesAfter = (fromIso: string, iso: string) => (Date.parse(iso) - Date.parse(fromIso)) / minute;

describe('First comment check start', () => {
  it('starts 5 minutes after publishing (TikTok 15) only for platforms with a first comment', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS', 'TIKTOK', 'FACEBOOK_REELS', 'YOUTUBE_SHORTS', 'THREADS']);
    const settings = { ...withComment(), FACEBOOK_REELS: { publishMode: 'PUBLISH' as const } };
    const { postId } = await harness.publishPost({ settings });

    for (const platform of ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS', 'THREADS'] as Platform[]) {
      await expect(harness.stateOf(postId, platform)).resolves.toBe('CHECKING');
      expect(minutesAfter(startedAt, (await harness.dueOf(postId, platform))!.checkAt)).toBe(5);
    }
    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('CHECKING');
    expect(minutesAfter(startedAt, (await harness.dueOf(postId, 'TIKTOK'))!.checkAt)).toBe(15);
    // No first comment, nothing to check.
    await expect(harness.stateOf(postId, 'FACEBOOK_REELS')).resolves.toBeUndefined();
    await expect(harness.dueOf(postId, 'FACEBOOK_REELS')).resolves.toBeUndefined();
    // Nothing is read before the first check is due.
    await harness.runChecks();
    expect(harness.listCalls()).toEqual([]);
  });

  it('never checks a TikTok inbox draft, which carries no first comment', async () => {
    const harness = await createHarness(['TIKTOK']);
    const { postId } = await harness.publishPost({
      settings: { TIKTOK: { publishMode: 'INBOX_DRAFT', firstComment } as PlatformSettings['TIKTOK'] }
    });
    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBeUndefined();
    await expect(harness.dueOf(postId, 'TIKTOK')).resolves.toBeUndefined();
  });

  it('starts nothing for PostPeer, reminder or direct TikTok rows', async () => {
    const store = createInMemoryPlatformPublishStore();
    // In-process (PostPeer) row.
    await store.inProcess.markAccepted({
      postId: 'peer', userId: seller, platform: 'INSTAGRAM_REELS', providerPostId: 'pp-1',
      acceptedAt: startedAt, nextCheckAt: startedAt
    });
    await store.inProcess.complete({
      postId: 'peer', platform: 'INSTAGRAM_REELS', providerPostId: 'pp-1',
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: startedAt }
    });
    // Reminder row answered POSTED.
    await store.reminder.ensurePending({ postId: 'reminder', userId: seller, platforms: ['INSTAGRAM_PERSONAL'], dueAt: startedAt });
    // Direct TikTok row (TIKTOK_PUBLISHER=direct): its runner never asks for a check.
    await store.provider.ensurePending({
      postId: 'direct', userId: seller, platforms: ['TIKTOK'], nextAttemptAt: startedAt, tikTokDirect: true
    });
    await store.provider.complete({
      postId: 'direct', platform: 'TIKTOK',
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: startedAt }
    });
    await expect(store.firstComment.listDue({ now: far, limit: 10 })).resolves.toEqual([]);
    for (const record of await store.listForPostIds(['peer', 'reminder', 'direct'])) {
      expect(record.firstCommentState).toBeUndefined();
    }
  });
});

describe('First comment checks', () => {
  it('records a comment PostProxy lists as published as POSTED, with no push', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS']);
    const { postId, remoteIds } = await harness.publishPost();

    await harness.runNextCheck(postId, 'INSTAGRAM_REELS');

    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('POSTED');
    await expect(harness.dueOf(postId, 'INSTAGRAM_REELS')).resolves.toBeUndefined();
    expect(harness.listCalls()).toEqual([{
      operation: 'listPostComments', postId: remoteIds.INSTAGRAM_REELS, profileId: harness.profiles.INSTAGRAM_REELS,
      page: 1, perPage: 50, from: new Date(Date.parse(startedAt) - 10 * minute).toISOString()
    }]);
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
    // Stored: only the matched comment's id, never its text.
    const stored = harness.fake.readComments(remoteIds.INSTAGRAM_REELS!)[0]!;
    const rows = await harness.platformPublishStore.listForPostIds([postId]);
    expect(JSON.stringify(rows)).not.toContain(firstComment);
    expect(stored.id).toMatch(/^cmt_/);
  });

  it('accepts a synced copy with other white space, also as a reply, and ignores other comments', async () => {
    const harness = await createHarness(['THREADS', 'YOUTUBE_SHORTS']);
    harness.fake.setFirstCommentStatus('absent');
    const { postId, remoteIds } = await harness.publishPost();
    harness.fake.addComment(remoteIds.THREADS!, { body: 'Nice video!', status: 'synced' });
    harness.fake.addComment(remoteIds.THREADS!, { body: '  Price  99,\nDM us ', status: 'synced' });
    harness.fake.addComment(remoteIds.YOUTUBE_SHORTS!, {
      body: 'How much?', status: 'synced', replies: [{ body: 'Price 99, DM us', status: 'synced' }]
    });

    await harness.runNextCheck(postId, 'THREADS');
    await harness.runNextCheck(postId, 'YOUTUBE_SHORTS');

    await expect(harness.stateOf(postId, 'THREADS')).resolves.toBe('POSTED');
    await expect(harness.stateOf(postId, 'YOUTUBE_SHORTS')).resolves.toBe('POSTED');
    expect(normalizeCommentText(' a   b\n\tc ')).toBe('a b c');
  });

  it('marks a failed comment NOT_POSTED and pushes the member once', async () => {
    const harness = await createHarness(['FACEBOOK_REELS']);
    harness.fake.setFirstCommentStatus('failed');
    const { postId } = await harness.publishPost();

    await harness.runNextCheck(postId, 'FACEBOOK_REELS');
    await harness.runNextCheck(postId, 'FACEBOOK_REELS');
    harness.advance(hour);
    await harness.runChecks();

    await expect(harness.stateOf(postId, 'FACEBOOK_REELS')).resolves.toBe('NOT_POSTED');
    expect(harness.notifyFirstComment).toHaveBeenCalledTimes(1);
    expect(harness.notifyFirstComment).toHaveBeenCalledWith({
      userId: seller, postId, platform: 'FACEBOOK_REELS', kind: 'NOT_POSTED'
    });
    expect(harness.listCalls()).toHaveLength(1);
  });

  it('prefers a live copy over a failed one, and keeps looking at a failed one PostProxy says may be there', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS', 'THREADS']);
    harness.fake.setFirstCommentStatus('failed');
    const { postId, remoteIds } = await harness.publishPost();
    harness.fake.addComment(remoteIds.INSTAGRAM_REELS!, { body: firstComment, status: 'synced' });
    const threadsComment = harness.fake.readComments(remoteIds.THREADS!)[0]!;
    harness.fake.updateComment(remoteIds.THREADS!, threadsComment.id, { providerNote: true });

    await harness.runNextCheck(postId, 'INSTAGRAM_REELS');
    await harness.runNextCheck(postId, 'THREADS');

    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('POSTED');
    await expect(harness.stateOf(postId, 'THREADS')).resolves.toBe('CHECKING');
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
  });

  it('looks again after 10, 15, 30 and 60 minutes, then hourly, and ends UNCONFIRMED at 6 hours with one push', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS']);
    harness.fake.setFirstCommentStatus('pending');
    const { postId } = await harness.publishPost();

    const checkTimes: number[] = [];
    for (let check = 0; check < 20; check += 1) {
      const at = await harness.runNextCheck(postId, 'INSTAGRAM_REELS');
      if (!at) break;
      checkTimes.push(minutesAfter(startedAt, at));
    }

    expect(checkTimes).toEqual([5, 15, 30, 60, 120, 180, 240, 300, 360]);
    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('UNCONFIRMED');
    expect(harness.notifyFirstComment).toHaveBeenCalledTimes(1);
    expect(harness.notifyFirstComment).toHaveBeenCalledWith({
      userId: seller, postId, platform: 'INSTAGRAM_REELS', kind: 'UNCONFIRMED'
    });
    expect([1, 2, 3, 4, 5, 9].map(readFirstCommentGapMs)).toEqual([10, 15, 30, 60, 60, 60].map((value) => value * minute));
  });

  it('keeps looking for a TikTok comment for 48 hours, since TikTok adds it after moderation', async () => {
    const harness = await createHarness(['TIKTOK']);
    harness.fake.setFirstCommentStatus('absent');
    const { postId } = await harness.publishPost();

    const checkTimes: number[] = [];
    for (let check = 0; check < 80; check += 1) {
      const at = await harness.runNextCheck(postId, 'TIKTOK');
      if (!at) break;
      checkTimes.push(minutesAfter(startedAt, at));
    }

    expect(checkTimes.slice(0, 6)).toEqual([15, 25, 40, 70, 130, 190]);
    expect(checkTimes.at(-2)).toBe(2830);
    expect(checkTimes.at(-1)).toBe(48 * 60);
    expect(checkTimes).toHaveLength(51);
    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('UNCONFIRMED');
    expect(harness.notifyFirstComment).toHaveBeenCalledTimes(1);
    expect(harness.pinCalls()).toEqual([]);
  });

  it('finds a comment that shows up on a later look', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS']);
    harness.fake.setFirstCommentStatus('delivery_unconfirmed');
    const { postId, remoteIds } = await harness.publishPost();
    await harness.runNextCheck(postId, 'INSTAGRAM_REELS');
    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('CHECKING');

    const comment = harness.fake.readComments(remoteIds.INSTAGRAM_REELS!)[0]!;
    harness.fake.updateComment(remoteIds.INSTAGRAM_REELS!, comment.id, { status: 'published' });
    await harness.runNextCheck(postId, 'INSTAGRAM_REELS');

    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('POSTED');
    await expect(harness.platformPublishStore.firstComment.listDue({ now: far, limit: 10 })).resolves.toEqual([]);
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
  });

  it.each([
    ['405', new PostProxyApiError({ operation: 'listPostComments', status: 405, kind: 'validation' })],
    ['404', new PostProxyApiError({ operation: 'listPostComments', status: 404, kind: 'not_found' })],
    ['422', new PostProxyApiError({ operation: 'listPostComments', status: 422, kind: 'validation' })]
  ])('ends UNCHECKED without a push when the comments list answers %s', async (_status, error) => {
    const harness = await createHarness(['TIKTOK']);
    const { postId, remoteIds } = await harness.publishPost();
    harness.fake.failCommentsFor(remoteIds.TIKTOK!, error);

    await harness.runNextCheck(postId, 'TIKTOK');

    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('UNCHECKED');
    await expect(harness.dueOf(postId, 'TIKTOK')).resolves.toBeUndefined();
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
    expect(harness.pinCalls()).toEqual([]);
  });

  it.each([
    ['a 5xx', new PostProxyApiError({ operation: 'listPostComments', status: 503, kind: 'unavailable' })],
    ['a network failure', new PostProxyRequestError({ operation: 'listPostComments', kind: 'network' })],
    ['a timeout', new PostProxyRequestError({ operation: 'listPostComments', kind: 'timeout' })]
  ])('tries again at the next gap after %s', async (_label, error) => {
    const harness = await createHarness(['INSTAGRAM_REELS']);
    const { postId, remoteIds } = await harness.publishPost();
    harness.fake.failCommentsFor(remoteIds.INSTAGRAM_REELS!, error);

    const at = (await harness.runNextCheck(postId, 'INSTAGRAM_REELS'))!;
    const due = (await harness.dueOf(postId, 'INSTAGRAM_REELS'))!;
    expect(due).toMatchObject({ state: 'CHECKING', checks: 1 });
    expect(minutesAfter(at, due.checkAt)).toBe(10);

    harness.fake.failCommentsFor(remoteIds.INSTAGRAM_REELS!, undefined);
    await harness.runNextCheck(postId, 'INSTAGRAM_REELS');
    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('POSTED');
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
  });

  it('stops the run after a rate limit and pauses PostProxy calls after a refused key', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS', 'THREADS']);
    const { postId, remoteIds } = await harness.publishPost();
    harness.setNow(new Date(Date.parse(startedAt) + 5 * minute).toISOString());
    harness.fake.failCommentsFor(remoteIds.INSTAGRAM_REELS!,
      new PostProxyApiError({ operation: 'listPostComments', status: 429, kind: 'rate_limited' }));
    harness.fake.failCommentsFor(remoteIds.THREADS!,
      new PostProxyApiError({ operation: 'listPostComments', status: 429, kind: 'rate_limited' }));

    await harness.runChecks();
    // One owner's rows run one after another: the rate limit stops the rest.
    expect(harness.listCalls()).toHaveLength(1);
    const waiting = await harness.platformPublishStore.firstComment.listDue({ now: far, limit: 10 });
    expect(waiting.map((row) => row.state)).toEqual(['CHECKING', 'CHECKING']);

    harness.fake.failCommentsFor(remoteIds.INSTAGRAM_REELS!,
      new PostProxyApiError({ operation: 'listPostComments', status: 401, kind: 'unauthorized' }));
    harness.fake.failCommentsFor(remoteIds.THREADS!, undefined);
    harness.advance(30 * minute);
    await harness.runChecks();
    expect(harness.publishing.isPaused()).toBe(true);
    expect(harness.onPauseStarted).toHaveBeenCalledWith(expect.objectContaining({ reason: 'UNAUTHORIZED' }));
    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('CHECKING');
    // While paused nothing is read.
    const calls = harness.listCalls().length;
    await harness.runChecks();
    expect(harness.listCalls()).toHaveLength(calls);
  });

  it('stops a row whose post is gone', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS']);
    const { postId } = await harness.publishPost();
    await harness.postStore.deleteAllForUser!(seller);

    await harness.runNextCheck(postId, 'INSTAGRAM_REELS');

    expect(harness.listCalls()).toEqual([]);
    await expect(harness.dueOf(postId, 'INSTAGRAM_REELS')).resolves.toBeUndefined();
    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('UNCHECKED');
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
  });

  it('stops a row that is no longer published or is delivered by someone else', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS']);
    const { postId } = await harness.publishPost();
    // Overwritten as FAILED by another writer.
    await harness.platformPublishStore.recordResults({
      postId, results: [{ platform: 'INSTAGRAM_REELS', status: 'FAILED', errorMessage: 'gone' }]
    });
    await harness.runNextCheck(postId, 'INSTAGRAM_REELS');
    expect(harness.listCalls()).toEqual([]);
    await expect(harness.dueOf(postId, 'INSTAGRAM_REELS')).resolves.toBeUndefined();

    // A direct TikTok row that somehow carries a check is never read either.
    const store = harness.platformPublishStore;
    await store.provider.ensurePending({
      postId: 'direct', userId: seller, platforms: ['TIKTOK'], nextAttemptAt: startedAt, tikTokDirect: true
    });
    await store.provider.complete({
      postId: 'direct', platform: 'TIKTOK',
      outcome: {
        status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: startedAt,
        firstComment: { checkAt: startedAt, now: startedAt }
      }
    });
    await harness.runChecks();
    expect(harness.listCalls()).toEqual([]);
    await expect(store.firstComment.listDue({ now: far, limit: 10 })).resolves.toEqual([]);
  });

  it('lets only one of two runs check a due row', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS']);
    harness.fake.setFirstCommentStatus('failed');
    const { postId } = await harness.publishPost();
    harness.setNow(new Date(Date.parse(startedAt) + 5 * minute).toISOString());

    await Promise.all([harness.runChecks(), harness.runChecks()]);

    expect(harness.listCalls()).toHaveLength(1);
    expect(harness.notifyFirstComment).toHaveBeenCalledTimes(1);
    await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('NOT_POSTED');
  });

  it('never logs a comment text or its author', async () => {
    const logs = [vi.spyOn(console, 'log'), vi.spyOn(console, 'warn'), vi.spyOn(console, 'error'), vi.spyOn(console, 'info')];
    try {
      const secret = 'SECRET first comment 7741';
      const harness = await createHarness(['INSTAGRAM_REELS', 'TIKTOK', 'THREADS']);
      harness.fake.setFirstCommentStatus('failed');
      const { postId, remoteIds } = await harness.publishPost({ settings: withComment(secret) });
      harness.fake.addComment(remoteIds.TIKTOK!, { body: secret, status: 'synced', profileId: harness.profiles.TIKTOK! });
      harness.fake.failCommentsFor(remoteIds.THREADS!,
        new PostProxyApiError({ operation: 'listPostComments', status: 200, kind: 'bad_response' }));
      for (let check = 0; check < 60; check += 1) {
        const due = (await harness.platformPublishStore.firstComment.listDue({ now: far, limit: 10 }))[0];
        if (!due) break;
        harness.setNow(due.checkAt);
        await harness.runChecks();
      }
      await expect(harness.stateOf(postId, 'INSTAGRAM_REELS')).resolves.toBe('NOT_POSTED');
      await expect(harness.stateOf(postId, 'THREADS')).resolves.toBe('UNCHECKED');
      const printed = JSON.stringify([
        ...logs.flatMap((spy) => spy.mock.calls),
        vi.mocked(reportMonitoringError).mock.calls.map(([error, context]) => [String(error), context])
      ]);
      expect(printed).not.toContain('SECRET');
      expect(printed).not.toContain('author');
    } finally {
      for (const spy of logs) spy.mockRestore();
    }
  });
});

describe('TikTok first comment pin', () => {
  it('pins a found comment and reads the pin at the next look', async () => {
    const harness = await createHarness(['TIKTOK']);
    const { postId, remoteIds } = await harness.publishPost();

    await harness.runNextCheck(postId, 'TIKTOK');
    const comment = harness.fake.readComments(remoteIds.TIKTOK!)[0]!;
    expect(harness.pinCalls()).toEqual([{
      operation: 'pinComment', postId: remoteIds.TIKTOK, profileId: harness.profiles.TIKTOK, commentId: comment.id
    }]);
    const due = (await harness.dueOf(postId, 'TIKTOK'))!;
    expect(due).toMatchObject({ state: 'PIN_REQUESTED', checks: 1, commentId: comment.id });
    // While the pin is waiting the member reads POSTED.
    expect(minutesAfter(startedAt, due.checkAt)).toBe(25);

    await harness.runNextCheck(postId, 'TIKTOK');
    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('PINNED');
    await expect(harness.dueOf(postId, 'TIKTOK')).resolves.toBeUndefined();
    expect(harness.pinCalls()).toHaveLength(1);
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
  });

  it('pins again while TikTok shows it unpinned, at most 3 requests, then PIN_FAILED', async () => {
    const harness = await createHarness(['TIKTOK']);
    harness.fake.setPinConfirms(false);
    const { postId } = await harness.publishPost();

    for (let check = 0; check < 10; check += 1) {
      if (!await harness.runNextCheck(postId, 'TIKTOK')) break;
    }

    expect(harness.pinCalls()).toHaveLength(maxFirstCommentPinRequests);
    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('PIN_FAILED');
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
  });

  it('reads a missing pin state after an accepted request as pinned', async () => {
    const harness = await createHarness(['TIKTOK']);
    harness.fake.setPinConfirms(false);
    const { postId, remoteIds } = await harness.publishPost();
    await harness.runNextCheck(postId, 'TIKTOK');
    const comment = harness.fake.readComments(remoteIds.TIKTOK!)[0]!;
    harness.fake.updateComment(remoteIds.TIKTOK!, comment.id, { pinned: undefined });

    await harness.runNextCheck(postId, 'TIKTOK');

    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('PINNED');
    expect(harness.pinCalls()).toHaveLength(1);
  });

  it('records an already pinned comment as PINNED without a request', async () => {
    const harness = await createHarness(['TIKTOK']);
    const { postId, remoteIds } = await harness.publishPost();
    const comment = harness.fake.readComments(remoteIds.TIKTOK!)[0]!;
    harness.fake.updateComment(remoteIds.TIKTOK!, comment.id, { pinned: true });

    await harness.runNextCheck(postId, 'TIKTOK');

    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('PINNED');
    expect(harness.pinCalls()).toEqual([]);
  });

  it.each([
    ['405', new PostProxyApiError({ operation: 'pinComment', status: 405, kind: 'validation' })],
    ['403', new PostProxyApiError({ operation: 'pinComment', status: 403, kind: 'unauthorized' })],
    ['404', new PostProxyApiError({ operation: 'pinComment', status: 404, kind: 'not_found' })]
  ])('ends PIN_FAILED at once when the pin is refused with %s', async (_status, error) => {
    const harness = await createHarness(['TIKTOK']);
    const { postId } = await harness.publishPost();
    vi.spyOn(harness.fake, 'pinComment').mockRejectedValueOnce(error);

    await harness.runNextCheck(postId, 'TIKTOK');

    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('PIN_FAILED');
    await expect(harness.dueOf(postId, 'TIKTOK')).resolves.toBeUndefined();
    expect(harness.notifyFirstComment).not.toHaveBeenCalled();
  });

  it('tries a pin again after a passing failure, counting it toward the 3', async () => {
    const harness = await createHarness(['TIKTOK']);
    const { postId } = await harness.publishPost();
    const pin = vi.spyOn(harness.fake, 'pinComment')
      .mockRejectedValueOnce(new PostProxyApiError({ operation: 'pinComment', status: 502, kind: 'unavailable' }))
      .mockRejectedValueOnce(new PostProxyRequestError({ operation: 'pinComment', kind: 'network' }));

    await harness.runNextCheck(postId, 'TIKTOK');
    expect(await harness.dueOf(postId, 'TIKTOK')).toMatchObject({ state: 'POSTED', checks: 1 });
    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('POSTED');
    await harness.runNextCheck(postId, 'TIKTOK');
    expect(await harness.dueOf(postId, 'TIKTOK')).toMatchObject({ state: 'POSTED', checks: 2 });
    // The third request goes through and TikTok confirms it.
    await harness.runNextCheck(postId, 'TIKTOK');
    expect(await harness.dueOf(postId, 'TIKTOK')).toMatchObject({ state: 'PIN_REQUESTED', checks: 3 });
    await harness.runNextCheck(postId, 'TIKTOK');

    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('PINNED');
    expect(pin).toHaveBeenCalledTimes(3);
  });

  it('ends PIN_FAILED when the third pin request fails on the way', async () => {
    const harness = await createHarness(['TIKTOK']);
    const { postId } = await harness.publishPost();
    const unavailable = () => new PostProxyApiError({ operation: 'pinComment', status: 503, kind: 'unavailable' });
    vi.spyOn(harness.fake, 'pinComment')
      .mockRejectedValueOnce(unavailable()).mockRejectedValueOnce(unavailable()).mockRejectedValueOnce(unavailable());

    for (let check = 0; check < 10; check += 1) {
      if (!await harness.runNextCheck(postId, 'TIKTOK')) break;
    }

    await expect(harness.stateOf(postId, 'TIKTOK')).resolves.toBe('PIN_FAILED');
  });

  it('never pins on another platform', async () => {
    const harness = await createHarness(['INSTAGRAM_REELS', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS', 'THREADS']);
    const { postId } = await harness.publishPost();
    for (const platform of ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS', 'THREADS'] as Platform[]) {
      await harness.runNextCheck(postId, platform);
      await expect(harness.stateOf(postId, platform)).resolves.toBe('POSTED');
    }
    expect(harness.pinCalls()).toEqual([]);
  });
});
