import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createPostProxyPostSettler, postProxyPlatformRejectedMessages } from '../postProxy/postProxyPublishing.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import type { PlatformSettings, TikTokDirectPostSettings } from '../posts/platformSettings.js';
import { createPostStore, type Platform } from '../posts/postStore.js';
import { createSocialProviderRules } from '../socialConnections/socialConnectionProviders.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createFakeTikTokClient } from './fakeTikTokClient.js';
import { TikTokApiError, TikTokRequestError, tikTokUploadChunkHeaders } from './tikTokClient.js';
import { createSignedRangeMediaReader, TikTokMediaReadError, type RangeFetch } from './tikTokMediaReader.js';
import { createTikTokPublishing, tikTokDailyPostLimitMessage } from './tikTokPublishing.js';
import { TikTokReconnectRequiredError } from './tikTokTokenService.js';

const startedAt = '2026-11-29T10:00:00.000Z';
const seller = 'seller';
const minuteMs = 60_000;
const hourMs = 60 * minuteMs;
const mb = 1024 * 1024;

const reconnectMessage = 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED';
const settingsChangedMessage =
  'TikTok publishing options changed. Review the account and publishing settings before trying again.';
const directPostClosedMessage =
  'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.';
const unconfirmedMessage = 'Publishing result could not be confirmed. Check the platform before trying again.';

const directSettings = (overrides: Partial<TikTokDirectPostSettings> = {}): TikTokDirectPostSettings => ({
  publishMode: 'DIRECT_POST', privacyLevel: 'SELF_ONLY', disableComment: false, disableDuet: true, disableStitch: false,
  brandContentToggle: false, brandOrganicToggle: false, isAigc: true, videoDurationSeconds: 30,
  musicUsageConfirmed: true, brandedContentPolicyConfirmed: false, creatorInfoRevision: 'a'.repeat(64), ...overrides
});

// A stored object served by ranged GETs, like a signed R2 URL.
const createRangedStorage = (bytes: Uint8Array) => {
  const ranges: string[] = [];
  const fetchImpl: RangeFetch = async (_url, init) => {
    const range = (init.headers as Record<string, string>).Range!;
    ranges.push(range);
    const [, first, last] = /^bytes=(\d+)-(\d+)$/.exec(range)!;
    const start = Number(first);
    const end = Math.min(Number(last), bytes.byteLength - 1);
    const body = bytes.slice(start, end + 1);
    return {
      status: 206,
      headers: {
        get: (name: string) => name.toLowerCase() === 'content-range'
          ? `bytes ${start}-${end}/${bytes.byteLength}`
          : name.toLowerCase() === 'content-length' ? String(body.byteLength) : null
      },
      arrayBuffer: async () => body.buffer.slice(body.byteOffset, body.byteOffset + body.byteLength) as ArrayBuffer
    };
  };
  const createDownloadUrl = vi.fn(async (key: string) => `https://r2.example/${key}?signature=secret`);
  return { ranges, createDownloadUrl, reader: createSignedRangeMediaReader({ createDownloadUrl, fetchImpl }) };
};

const createHarness = async ({
  videoBytes = 25 * mb + 3,
  appAudited = false,
  tikTokDirectPostEnabled = true,
  readOwnerPlan
}: {
  videoBytes?: number;
  appAudited?: boolean;
  tikTokDirectPostEnabled?: boolean;
  readOwnerPlan?: (userId: string) => Promise<SubscriptionPlan>;
} = {}) => {
  let current = new Date(startedAt);
  const now = () => current;
  const advance = (ms: number) => { current = new Date(current.getTime() + ms); };
  const tiktok = createFakeTikTokClient({ now });
  const { code } = tiktok.authorize({ openId: 'open-1', displayName: 'Mina' });
  let tokenSet = await tiktok.exchangeCode({ code });
  tiktok.calls.length = 0;
  // Like the token service: a fresh access token, refreshed after 2 hours.
  const tokens = { getAccessToken: vi.fn(async () => {
    if (tokenSet.accessExpiresAt.getTime() <= now().getTime()) tokenSet = await tiktok.refreshAccessToken(tokenSet.refreshToken);
    return tokenSet.accessToken;
  }) };
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const notifier = { notifyPublishResult: vi.fn(async () => undefined) };
  const settlePost = createPostProxyPostSettler({ postStore, platformPublishStore, notifier });
  const video = new Uint8Array(videoBytes);
  for (let index = 0; index < video.byteLength; index += 4096) video[index] = index % 251;
  const storage = createRangedStorage(video);
  const tikTokConnection = await socialConnectionStore.upsert({
    userId: seller, platform: 'TIKTOK', provider: 'TIKTOK', postPeerAccountId: 'tiktok:open-1',
    externalAccountId: 'open-1', displayName: 'Mina'
  });
  // Every stored direct connection has its tokens here.
  const rules = createSocialProviderRules({
    tikTokDirect: true,
    tikTokCredentials: { getByConnection: async (connectionId) => connectionId === tikTokConnection.id
      ? { userId: seller } as never : undefined }
  });
  const publishing = createTikTokPublishing({
    client: tiktok, tokens, rules, media: storage.reader, postStore, platformPublishStore, socialConnectionStore,
    settlePost, assertOwnerActive: async () => undefined, runWithOwnerLifetime: async (_ownerId, operation) => operation(),
    tikTokDirectPostEnabled, appAudited, now, sleep: async () => undefined,
    ...(readOwnerPlan ? { readOwnerPlan } : {})
  });
  const provider = platformPublishStore.provider;

  const createPost = async ({ scheduledAt, settings = directSettings(), platforms = ['TIKTOK'] }: {
    scheduledAt?: string; settings?: PlatformSettings['TIKTOK']; platforms?: Platform[];
  } = {}) => {
    const target = buildPlatformTarget(tikTokConnection);
    const result = await postStore.createWithinMonthlyLimit({
      userId: seller, caption: 'Launch day #sale', videoS3Key: `uploads/${seller}/clip/video.mp4`,
      platforms, platformSettings: { TIKTOK: settings! }, platformTargets: { TIKTOK: target },
      ...(scheduledAt ? { scheduledAt } : {}), publishProvider: 'POSTPROXY', tikTokDirectDelivery: true,
      monthlyPostUnitLimit: 100, now: now().toISOString()
    });
    if (!result.ok) throw new Error('post not created');
    await provider.ensurePending({
      postId: result.post.id, userId: seller, platforms, nextAttemptAt: now().toISOString(),
      dueAt: scheduledAt ?? now().toISOString(), tikTokDirect: true
    });
    return result.post;
  };
  const row = async (postId: string) => (await provider.listForPost(postId)).find((entry) => entry.platform === 'TIKTOK')!;
  const record = async (postId: string) =>
    (await platformPublishStore.listForPostIds([postId])).find((entry) => entry.platform === 'TIKTOK')!;
  const post = (postId: string) => postStore.findOwned({ postId, userId: seller });
  const sends = () => tiktok.calls.filter((call) => call === 'initDirectPost' || call === 'initInboxUpload');
  return {
    publishing, tiktok, tokens, provider, storage, notifier, now, advance, createPost, row, record, post, sends,
    platformPublishStore
  };
};

describe('direct TikTok publishing', () => {
  it('waits for the post time, then sends a Direct Post in 10 MB ranges and finishes it once', async () => {
    const harness = await createHarness();
    const { publishing, tiktok, advance, createPost, row, record, post, notifier, storage } = harness;
    const scheduledAt = new Date(Date.parse(startedAt) + hourMs).toISOString();
    const created = await createPost({ scheduledAt });
    expect(await row(created.id)).toMatchObject({ deliveryProvider: 'TIKTOK', providerNextAttemptAt: scheduledAt });

    // Nothing goes to TikTok before the post's time.
    await publishing.runOnce();
    expect(tiktok.calls).toEqual([]);

    advance(hourMs);
    await publishing.runOnce();
    expect(tiktok.calls).toEqual(['queryCreatorInfo', 'initDirectPost', 'uploadChunk', 'uploadChunk']);
    const sent = await row(created.id);
    expect(sent.providerPostId).toMatch(/^v_pub_/);
    expect(tiktok.readPublish(sent.providerPostId!)).toMatchObject({
      kind: 'direct',
      postInfo: {
        title: 'Launch day #sale', privacyLevel: 'SELF_ONLY', disableComment: false, disableDuet: true,
        disableStitch: false, brandContentToggle: false, brandOrganicToggle: false, isAigc: true
      },
      source: { kind: 'FILE_UPLOAD', videoSize: 25 * mb + 3, chunkSize: 10 * mb, totalChunkCount: 2 }
    });
    // The remainder rides on the last chunk; one size probe, then one range per chunk.
    expect(tiktok.readUploads(sent.providerPostId!).map(({ firstByte, lastByte, totalBytes }) => ({ firstByte, lastByte, totalBytes })))
      .toEqual([
        { firstByte: 0, lastByte: 10 * mb - 1, totalBytes: 25 * mb + 3 },
        { firstByte: 10 * mb, lastByte: 25 * mb + 2, totalBytes: 25 * mb + 3 }
      ]);
    expect(storage.ranges).toEqual(['bytes=0-0', `bytes=0-${10 * mb - 1}`, `bytes=${10 * mb}-${25 * mb + 2}`]);
    expect(storage.createDownloadUrl).toHaveBeenCalledTimes(1);
    // First result check a minute after the upload.
    expect(sent.providerNextAttemptAt).toBe(new Date(Date.parse(scheduledAt) + minuteMs).toISOString());

    advance(minuteMs);
    tiktok.setPublishStatus(sent.providerPostId!, { status: 'PUBLISH_COMPLETE', publicPostIds: ['7300000000000000001'] });
    await publishing.runOnce();
    expect(await record(created.id)).toMatchObject({
      status: 'PUBLISHED', externalPostId: '7300000000000000001', deliveryOutcome: 'PRIVATE'
    });
    expect(await post(created.id)).toMatchObject({ status: 'PUBLISHED' });
    expect(notifier.notifyPublishResult).toHaveBeenCalledTimes(1);
    expect(notifier.notifyPublishResult).toHaveBeenCalledWith({ userId: seller, postId: created.id, outcome: 'PUBLISHED' });

    await publishing.runOnce();
    expect(notifier.notifyPublishResult).toHaveBeenCalledTimes(1);
  });

  it('sends an inbox draft without creator info and finishes it as a draft', async () => {
    const { publishing, tiktok, createPost, row, record, advance } = await createHarness({ videoBytes: 3 * mb });
    const created = await createPost({ settings: { publishMode: 'INBOX_DRAFT' } });
    await publishing.runOnce();
    expect(tiktok.calls).toEqual(['initInboxUpload', 'uploadChunk']);
    const sent = await row(created.id);
    expect(tiktok.readPublish(sent.providerPostId!)).toMatchObject({
      kind: 'inbox', source: { kind: 'FILE_UPLOAD', videoSize: 3 * mb, chunkSize: 3 * mb, totalChunkCount: 1 }
    });
    advance(minuteMs);
    tiktok.setPublishStatus(sent.providerPostId!, { status: 'SEND_TO_USER_INBOX' });
    await publishing.runOnce();
    const result = await record(created.id);
    expect(result).toMatchObject({ status: 'PUBLISHED', deliveryOutcome: 'DRAFT' });
    expect(result).not.toHaveProperty('externalPostId');
  });

  it('never uploads when the row changed while TikTok answered the init', async () => {
    const { publishing, tiktok, createPost, row, provider } = await createHarness();
    const created = await createPost();
    const init = tiktok.initDirectPost.bind(tiktok);
    vi.spyOn(tiktok, 'initDirectPost').mockImplementationOnce(async (input) => {
      const answer = await init(input);
      // A cancel or edit moves the row to the next generation meanwhile.
      await provider.requeue({
        postId: created.id, platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: startedAt
      });
      return answer;
    });
    await publishing.runOnce();
    expect(tiktok.calls).not.toContain('uploadChunk');
    expect(await row(created.id)).toMatchObject({ providerGeneration: 1, status: 'PENDING' });
    expect((await row(created.id)).providerPostId).toBeUndefined();
  });

  it('retries a chunk on a passing error and requeues the row when the upload fails', async () => {
    const { publishing, tiktok, createPost, row, advance, sends } = await createHarness();
    const created = await createPost();
    const upload = vi.spyOn(tiktok, 'uploadChunk');
    upload.mockRejectedValueOnce(new TikTokApiError({ operation: 'uploadChunk', status: 503, kind: 'unavailable' }));
    await publishing.runOnce();
    // Retried in place: one init, both chunks arrived.
    const first = await row(created.id);
    expect(sends()).toHaveLength(1);
    expect(tiktok.readUploads(first.providerPostId!)).toHaveLength(2);

    const second = await createPost();
    upload.mockRejectedValueOnce(new TikTokApiError({
      operation: 'uploadChunk', status: 403, kind: 'refused', code: 'upload_url_refused'
    }));
    await publishing.runOnce();
    const requeued = await row(second.id);
    expect(requeued).toMatchObject({ status: 'PENDING', providerGeneration: 1, providerAttempts: 1 });
    expect(requeued.providerPostId).toBeUndefined();
    expect(requeued.providerNextAttemptAt).toBe(new Date(Date.parse(startedAt) + 30_000).toISOString());

    advance(30_000);
    await publishing.runOnce();
    const resent = await row(second.id);
    expect(resent.providerPostId).toBeDefined();
    expect(tiktok.readUploads(resent.providerPostId!)).toHaveLength(2);
    expect(sends()).toHaveLength(3);
  });

  it('refuses with a refund when creator info no longer allows the settings', async () => {
    const { publishing, tiktok, createPost, record, post, notifier, sends } = await createHarness();
    const created = await createPost();
    tiktok.setCreatorInfo('open-1', { maxVideoPostDurationSec: 10 });
    await publishing.runOnce();
    expect(sends()).toEqual([]);
    expect(await record(created.id)).toMatchObject({ status: 'FAILED', errorMessage: settingsChangedMessage });
    expect(await post(created.id)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
    expect(notifier.notifyPublishResult).toHaveBeenCalledTimes(1);
  });

  it('offers only SELF_ONLY while the app is not audited', async () => {
    const unaudited = await createHarness();
    unaudited.tiktok.setCreatorInfo('open-1', { privacyLevelOptions: ['PUBLIC_TO_EVERYONE', 'SELF_ONLY'] });
    const refused = await unaudited.createPost({ settings: directSettings({ privacyLevel: 'PUBLIC_TO_EVERYONE' }) });
    await unaudited.publishing.runOnce();
    expect(unaudited.sends()).toEqual([]);
    expect(await unaudited.record(refused.id)).toMatchObject({ status: 'FAILED', errorMessage: settingsChangedMessage });
    expect(await unaudited.post(refused.id)).toMatchObject({ refundedPlatforms: ['TIKTOK'] });

    const audited = await createHarness({ appAudited: true });
    audited.tiktok.setCreatorInfo('open-1', { privacyLevelOptions: ['PUBLIC_TO_EVERYONE', 'SELF_ONLY'] });
    const sent = await audited.createPost({ settings: directSettings({ privacyLevel: 'PUBLIC_TO_EVERYONE' }) });
    await audited.publishing.runOnce();
    expect((await audited.row(sent.id)).providerPostId).toBeDefined();
  });

  it("fails with TikTok's daily limit message and a refund when TikTok refuses for too many posts", async () => {
    const { publishing, tiktok, createPost, record, post } = await createHarness();
    const created = await createPost();
    vi.spyOn(tiktok, 'initDirectPost').mockRejectedValueOnce(new TikTokApiError({
      operation: 'initDirectPost', status: 403, kind: 'refused', code: 'spam_risk_too_many_posts'
    }));
    await publishing.runOnce();
    expect(await record(created.id)).toMatchObject({ status: 'FAILED', errorMessage: tikTokDailyPostLimitMessage });
    expect(await post(created.id)).toMatchObject({ refundedPlatforms: ['TIKTOK'] });

    // Other refusals (an unaudited app, an unverified URL) keep the TikTok message.
    const other = await createPost();
    vi.spyOn(tiktok, 'initDirectPost').mockRejectedValueOnce(new TikTokApiError({
      operation: 'initDirectPost', status: 403, kind: 'refused', code: 'unaudited_client_can_only_post_to_private_accounts'
    }));
    await publishing.runOnce();
    expect(await record(other.id)).toMatchObject({ status: 'FAILED', errorMessage: postProxyPlatformRejectedMessages.TIKTOK });
  });

  it('fails as reconnect required, refunded, when the token or permission is gone', async () => {
    const { publishing, tiktok, tokens, createPost, record, post } = await createHarness();
    const created = await createPost();
    tokens.getAccessToken.mockRejectedValueOnce(new TikTokReconnectRequiredError());
    await publishing.runOnce();
    expect(await record(created.id)).toMatchObject({ status: 'FAILED', errorMessage: reconnectMessage });
    expect(await post(created.id)).toMatchObject({ refundedPlatforms: ['TIKTOK'] });

    const scope = await createPost({ settings: { publishMode: 'INBOX_DRAFT' } });
    vi.spyOn(tiktok, 'initInboxUpload').mockRejectedValueOnce(new TikTokApiError({
      operation: 'initInboxUpload', status: 401, kind: 'scope', code: 'scope_not_authorized'
    }));
    await publishing.runOnce();
    expect(await record(scope.id)).toMatchObject({ status: 'FAILED', errorMessage: reconnectMessage });
  });

  it('fails a refused settings answer with the settings message', async () => {
    const { publishing, tiktok, createPost, record } = await createHarness();
    const created = await createPost();
    vi.spyOn(tiktok, 'initDirectPost').mockRejectedValueOnce(new TikTokApiError({
      operation: 'initDirectPost', status: 400, kind: 'validation', code: 'privacy_level_option_mismatch'
    }));
    await publishing.runOnce();
    expect(await record(created.id)).toMatchObject({ status: 'FAILED', errorMessage: settingsChangedMessage });
  });

  it('retries passing errors with the PostProxy delays and gives up 24 hours after the time, refunded', async () => {
    const { publishing, tiktok, createPost, row, record, post, advance } = await createHarness();
    const created = await createPost();
    const init = vi.spyOn(tiktok, 'initDirectPost');
    init.mockRejectedValue(new TikTokApiError({ operation: 'initDirectPost', status: 503, kind: 'unavailable' }));
    await publishing.runOnce();
    expect(await row(created.id)).toMatchObject({
      providerAttempts: 1, providerNextAttemptAt: new Date(Date.parse(startedAt) + 30_000).toISOString()
    });
    advance(30_000);
    init.mockRejectedValueOnce(new TikTokRequestError({ operation: 'initDirectPost', kind: 'network' }));
    await publishing.runOnce();
    expect(await row(created.id)).toMatchObject({ providerAttempts: 2 });
    advance(60_000);
    init.mockRejectedValueOnce(new TikTokApiError({
      operation: 'initDirectPost', status: 429, kind: 'rate_limited', retryAfterMs: 5 * minuteMs
    }));
    await publishing.runOnce();
    // Retry-After wins when it is longer.
    expect((await row(created.id)).providerNextAttemptAt)
      .toBe(new Date(Date.parse(startedAt) + 90_000 + 5 * minuteMs).toISOString());

    advance(24 * hourMs);
    await publishing.runOnce();
    expect(await record(created.id)).toMatchObject({
      status: 'FAILED', errorMessage: 'Publishing to this platform failed. Please try again later.'
    });
    expect(await post(created.id)).toMatchObject({ status: 'FAILED', refundedPlatforms: ['TIKTOK'] });
  });

  it('polls the status on its schedule; FAILED returns the unit and a stale upload is sent again', async () => {
    const { publishing, tiktok, createPost, row, record, post, advance, sends } = await createHarness({ videoBytes: 2 * mb });
    const failed = await createPost();
    await publishing.runOnce();
    const sent = await row(failed.id);
    advance(minuteMs);
    await publishing.runOnce();
    // Still processing: every 2 minutes during the first 20 minutes.
    expect((await row(failed.id)).providerNextAttemptAt).toBe(new Date(Date.parse(startedAt) + 3 * minuteMs).toISOString());
    advance(20 * minuteMs);
    await publishing.runOnce();
    expect((await row(failed.id)).providerNextAttemptAt).toBe(new Date(Date.parse(startedAt) + 31 * minuteMs).toISOString());
    advance(10 * minuteMs);
    tiktok.setPublishStatus(sent.providerPostId!, { status: 'FAILED', failReason: 'video_pull_failed' });
    await publishing.runOnce();
    expect(await record(failed.id)).toMatchObject({ status: 'FAILED', errorMessage: postProxyPlatformRejectedMessages.TIKTOK });
    // Owner rule 2026-12-06: TikTok said it failed, so nothing was posted.
    expect((await post(failed.id))?.refundedPlatforms).toEqual(['TIKTOK']);

    const stale = await createPost();
    await publishing.runOnce();
    const staleSent = await row(stale.id);
    // The upload never completed: still PROCESSING_UPLOAD two hours later.
    advance(2 * hourMs + minuteMs);
    await publishing.runOnce();
    const requeued = await row(stale.id);
    expect(requeued.providerGeneration).toBe(staleSent.providerGeneration + 1);
    const before = sends().length;
    await publishing.runOnce();
    expect(sends()).toHaveLength(before + 1);
    expect((await row(stale.id)).providerPostId).not.toBe(staleSent.providerPostId);
  });

  it('gives up on an unconfirmed result 72 hours after acceptance, without a refund', async () => {
    const { publishing, createPost, record, post, advance, tokens } = await createHarness({ videoBytes: mb });
    const created = await createPost({ settings: { publishMode: 'INBOX_DRAFT' } });
    await publishing.runOnce();
    advance(minuteMs);
    tokens.getAccessToken.mockRejectedValueOnce(new TikTokApiError({ operation: 'refreshAccessToken', status: 503, kind: 'unavailable' }));
    await publishing.runOnce();
    expect((await record(created.id)).status).toBe('PENDING');
    advance(73 * hourMs);
    tokens.getAccessToken.mockRejectedValueOnce(new TikTokApiError({ operation: 'refreshAccessToken', status: 503, kind: 'unavailable' }));
    await publishing.runOnce();
    expect(await record(created.id)).toMatchObject({ status: 'FAILED', errorMessage: unconfirmedMessage });
    expect((await post(created.id))?.refundedPlatforms ?? []).toEqual([]);
  });

  it('checks the Direct Post switch and the plan right before sending', async () => {
    const closed = await createHarness({ tikTokDirectPostEnabled: false });
    const direct = await closed.createPost();
    const draft = await closed.createPost({ settings: { publishMode: 'INBOX_DRAFT' } });
    await closed.publishing.runOnce();
    expect(await closed.record(direct.id)).toMatchObject({ status: 'FAILED', errorMessage: directPostClosedMessage });
    expect(await closed.post(direct.id)).toMatchObject({ refundedPlatforms: ['TIKTOK'] });
    expect((await closed.row(draft.id)).providerPostId).toBeDefined();

    const ended = await createHarness({ readOwnerPlan: async () => 'BASIC' });
    const scheduledAt = new Date(Date.parse(startedAt) + hourMs).toISOString();
    const scheduled = await ended.createPost({ scheduledAt });
    ended.advance(hourMs);
    await ended.publishing.runOnce();
    expect(await ended.record(scheduled.id)).toMatchObject({ status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' });
    expect(ended.sends()).toEqual([]);
  });

  it('never logs tokens, upload or media URLs, or captions', async () => {
    const lines: string[] = [];
    const spies = (['log', 'info', 'warn', 'error'] as const).map((level) =>
      vi.spyOn(console, level).mockImplementation((...args: unknown[]) => { lines.push(args.map(String).join(' ')); }));
    try {
      const { publishing, tiktok, createPost, advance } = await createHarness();
      await createPost();
      vi.spyOn(tiktok, 'uploadChunk').mockRejectedValueOnce(new TikTokApiError({
        operation: 'uploadChunk', status: 403, kind: 'refused', code: 'upload_url_refused'
      }));
      await publishing.runOnce();
      await createPost();
      vi.spyOn(tiktok, 'initDirectPost').mockRejectedValueOnce(new TikTokRequestError({ operation: 'initDirectPost', kind: 'timeout' }));
      advance(minuteMs);
      await publishing.runOnce();
    } finally {
      for (const spy of spies) spy.mockRestore();
    }
    expect(lines.length).toBeGreaterThan(0);
    expect(lines.join(' | ')).not.toMatch(/act_|rft_|signature|upload_id|https:|Launch day/);
  });

  it('waits again when the row is read before the post time', async () => {
    const { publishing, tiktok, createPost, row, provider } = await createHarness();
    const scheduledAt = new Date(Date.parse(startedAt) + hourMs).toISOString();
    const created = await createPost({ scheduledAt });
    // A requeue that set the next attempt too early (an older build).
    await provider.requeue({ postId: created.id, platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: startedAt });
    await publishing.runOnce();
    expect(tiktok.calls).toEqual([]);
    expect(await row(created.id)).toMatchObject({ providerNextAttemptAt: scheduledAt, providerAttempts: 0 });
  });
});

describe('TikTok upload pieces', () => {
  it('builds the chunk headers TikTok expects', () => {
    expect(tikTokUploadChunkHeaders({ chunk: new Uint8Array(10), firstByte: 20, totalBytes: 30 })).toEqual({
      'Content-Type': 'video/mp4', 'Content-Length': '10', 'Content-Range': 'bytes 20-29/30'
    });
    expect(() => tikTokUploadChunkHeaders({ chunk: new Uint8Array(10), firstByte: 25, totalBytes: 30 })).toThrow(RangeError);
  });

  it('refuses a storage answer that ignored the range, without reading it', async () => {
    const cancel = vi.fn(async () => undefined);
    const arrayBuffer = vi.fn(async () => new ArrayBuffer(8));
    const reader = createSignedRangeMediaReader({
      createDownloadUrl: async () => 'https://r2.example/video?signature=secret',
      fetchImpl: async () => ({ status: 200, headers: { get: () => null }, arrayBuffer, body: { cancel } })
    });
    const failure = await reader.open('uploads/seller/clip/video.mp4').catch((error: unknown) => error);
    expect(failure).toBeInstanceOf(TikTokMediaReadError);
    expect(String(failure)).not.toContain('signature');
    expect(arrayBuffer).not.toHaveBeenCalled();
    expect(cancel).toHaveBeenCalled();
  });
});
