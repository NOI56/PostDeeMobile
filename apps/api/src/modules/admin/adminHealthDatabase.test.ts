import { randomUUID } from 'node:crypto';
import { PrismaClient, type Platform, type Prisma } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPrismaHealthSource } from './adminHealthStore.js';
import { computeHealthReport, type HealthSnapshot } from './adminHealth.js';

// This suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin health tests require the dedicated loopback fixture database on port 55439');
  }
}

// Health suite year: 2021. Rows of the other suites dated after asOf never
// count, but rows dated before it (the 2019 and 2020 suites) can, because a
// stuck row has no lower time bound. The exact assertions therefore read
// through transaction-local temporary views that show only this suite's rows
// (rolled back with the read); one more read on the real tables checks that
// they contain at least these rows.
const asOf = new Date('2021-06-15T12:00:00.000Z');
const minute = 60_000; const hour = 60 * minute; const day = 24 * hour;
const ago = (ms: number) => new Date(asOf.getTime() - ms);
const iso = (ms: number) => ago(ms).toISOString();
const joined = new Date('2021-01-01T00:00:00.000Z');

describe.skipIf(!databaseUrl).sequential('admin system health on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const prefix = `admin-health-${randomUUID()}`;
  const id = (label: string) => `${prefix}-${label}`;
  const ownedUsers: string[] = [];
  const users: Record<string, string> = {};
  const posts: Record<string, string> = {};
  const scopes: [string, string][] = [['User', 'id'], ['Post', 'id'], ['PlatformPublish', 'id'], ['PostProxyPendingDelete', 'providerPostId'],
    ['ManagedUploadSession', 'id'], ['ManagedUploadOwner', 'ownerId'], ['ProviderWebhookEvent', 'deliveryId'], ['SupportThread', 'userId'],
    ['SupportMessage', 'id'], ['ReleasedPostMedia', 'id'], ['AdminAccountDeletion', 'requestId'], ['SocialGroupCleanupEvent', 'id']];
  // Every snapshot transaction of the source sees only this suite's rows (and
  // runs in the given session time zone); the views go with a rollback.
  const scoped = (zone = 'UTC', seen: string[] = []) => new Proxy(prisma, { get(target, property) {
    if (property === '$transaction') {
      return async (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) => {
        const rollback = new Error('rollback'); let result: unknown;
        try {
          await target.$transaction(async tx => {
            await tx.$executeRawUnsafe(`SET LOCAL TIME ZONE '${zone}'`);
            seen.push((await tx.$queryRaw<{ zone: string }[]>`SELECT current_setting('TimeZone') AS zone`)[0].zone);
            for (const [table, column] of scopes) {
              await tx.$executeRawUnsafe(`CREATE TEMP VIEW "${table}" AS SELECT * FROM public."${table}" WHERE "${column}" LIKE '${prefix}%'`);
            }
            result = await operation(tx);
            throw rollback;
          }, options);
        } catch (error) { if (error !== rollback) throw error; }
        return result;
      };
    }
    const value = Reflect.get(target, property, target);
    return typeof value === 'function' ? value.bind(target) : value;
  } }) as PrismaClient;

  const user = async (label: string) => {
    const userId = id(label); ownedUsers.push(userId); users[label] = userId;
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test`, displayName: label,
      createdAt: joined, updatedAt: joined } });
    return userId;
  };
  const post = async (label: string, userLabel: string, data: Partial<Prisma.PostUncheckedCreateInput> & { createdAt: Date }) => {
    posts[label] = id(`post-${label}`);
    await prisma.post.create({ data: { id: posts[label], userId: users[userLabel], caption: 'Synthetic health fixture',
      videoS3Key: `fixture/${label}.mp4`, status: 'QUEUED', selectedPlatforms: ['TIKTOK'], updatedAt: data.createdAt, ...data } });
  };
  const publish = async (postLabel: string, platform: Platform, data: Partial<Prisma.PlatformPublishUncheckedCreateInput> & { createdAt: Date }) => {
    await prisma.platformPublish.create({ data: { id: id(`pp-${postLabel}-${platform}`), postId: posts[postLabel], platform,
      status: 'PENDING', updatedAt: data.createdAt, ...data } });
  };
  // A finished post with one final row.
  const result = async (label: string, platform: Platform, data: Omit<Partial<Prisma.PlatformPublishUncheckedCreateInput>, 'createdAt'>) => {
    await post(label, 'alpha', { status: 'PUBLISHED', selectedPlatforms: [platform], publishProvider: 'POSTPROXY', createdAt: ago(10 * day) });
    await publish(label, platform, { createdAt: ago(10 * day), ...data });
  };
  const session = async (label: string, data: Partial<Prisma.ManagedUploadSessionUncheckedCreateInput> & { createdAt: Date; expiresAt: Date }) => {
    const key = id(`upload-${label}`);
    await prisma.managedUploadSession.create({ data: { id: key, ownerId: users.alpha, storageUploadId: key, videoS3Key: `fixture/${key}.mp4`,
      fileName: 'clip.mp4', contentType: 'video/mp4', sizeBytes: 100, partSizeBytes: 8 * 1024 * 1024, partCount: 1, status: 'UPLOADING',
      updatedAt: data.createdAt, ...data } });
  };
  const thread = async (userLabel: string, status: string, updatedAt: Date, messages: { sender: 'MEMBER' | 'TEAM' | 'BOT'; at: Date }[]) => {
    const userId = users[userLabel];
    await prisma.supportThread.create({ data: { userId, status, lastSender: messages.at(-1)!.sender, lastMessageId: id(`${userLabel}-m${messages.length - 1}`),
      lastPreview: 'fixture', lastMessageAt: messages.at(-1)!.at, createdAt: messages[0].at, updatedAt } });
    await prisma.supportMessage.createMany({ data: messages.map((m, i) => ({ id: id(`${userLabel}-m${i}`), userId, sender: m.sender,
      authorId: m.sender === 'TEAM' ? 'fixture-owner' : null, body: 'fixture', createdAt: m.at })) });
  };

  beforeAll(async () => {
    for (const label of ['alpha', 'beta', 'gamma', 'delta']) await user(label);

    // scheduled: in-process posts and outbox rows not handed over.
    await post('late11', 'alpha', { selectedPlatforms: ['TIKTOK', 'INSTAGRAM_REELS'], scheduledAt: ago(11 * minute), createdAt: ago(2 * day) });
    await post('postNow70', 'alpha', { selectedPlatforms: ['YOUTUBE_SHORTS'], createdAt: ago(70 * minute) });
    await post('exactly10', 'alpha', { scheduledAt: ago(10 * minute), createdAt: ago(day) });
    await post('future', 'alpha', { scheduledAt: ago(-day), createdAt: ago(day) });
    await post('createdLater', 'alpha', { scheduledAt: ago(day), createdAt: ago(-minute) });
    await post('draft', 'alpha', { status: 'DRAFT', scheduledAt: ago(day), createdAt: ago(2 * day) });
    await post('proxy', 'alpha', { selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'], publishProvider: 'POSTPROXY',
      scheduledAt: ago(45 * minute), createdAt: ago(2 * day) });
    await publish('proxy', 'TIKTOK', { providerDueAt: ago(30 * minute), providerAttempts: 3, createdAt: ago(2 * day) });
    await publish('proxy', 'FACEBOOK_REELS', { providerDueAt: ago(30 * minute), providerAttempts: 2, createdAt: ago(2 * day) });
    await publish('proxy', 'YOUTUBE_SHORTS', { providerPostId: id('accepted-yt'), providerAcceptedAt: ago(2 * day),
      providerDueAt: ago(45 * minute), createdAt: ago(2 * day) });
    await post('proxyFuture', 'alpha', { publishProvider: 'POSTPROXY', scheduledAt: ago(-2 * hour), createdAt: ago(day) });
    await publish('proxyFuture', 'TIKTOK', { providerDueAt: ago(-2 * hour), providerAttempts: 5, createdAt: ago(day) });

    // publishing: claimed in-process posts and accepted rows without a result.
    await post('claimed31', 'alpha', { status: 'PUBLISHING', createdAt: ago(2 * day), updatedAt: ago(31 * minute) });
    await post('claimed29', 'alpha', { status: 'PUBLISHING', createdAt: ago(2 * day), updatedAt: ago(29 * minute) });
    await post('accepted4h', 'beta', { selectedPlatforms: ['INSTAGRAM_REELS'], publishProvider: 'POSTPROXY', createdAt: ago(day) });
    await publish('accepted4h', 'INSTAGRAM_REELS', { providerPostId: id('accepted-ig'), providerAcceptedAt: ago(day), providerAttempts: 4,
      providerDueAt: ago(4 * hour), createdAt: ago(day), updatedAt: ago(minute) });

    // Owed provider deletes.
    await prisma.postProxyPendingDelete.createMany({ data: [['old', 30 * hour], ['new', 2 * hour], ['later', -hour]].map(([label, ms]) =>
      ({ providerPostId: id(`delete-${label as string}`), createdAt: ago(ms as number), nextAttemptAt: ago(0) })) });

    // Uploads: alpha's sessions, beta and gamma's unfinished account deletions.
    await prisma.managedUploadOwner.createMany({ data: [
      { ownerId: users.alpha, status: 'ACTIVE', createdAt: joined, updatedAt: joined },
      { ownerId: users.beta, status: 'DELETING', deletionAuthorizedAt: ago(3 * hour), createdAt: joined, updatedAt: ago(minute) },
      { ownerId: users.gamma, status: 'DELETING', deletionAuthorizedAt: ago(90 * minute), createdAt: joined, updatedAt: ago(90 * minute) },
      { ownerId: users.delta, status: 'DELETING', createdAt: joined, updatedAt: ago(59 * minute) }] });
    await session('expired61', { createdAt: ago(5 * hour), expiresAt: ago(61 * minute) });
    await session('expired59', { createdAt: ago(4 * hour), expiresAt: ago(59 * minute) });
    await session('completing16', { status: 'COMPLETING', operationStartedAt: ago(16 * minute), createdAt: ago(30 * minute), expiresAt: ago(-3 * hour) });
    await session('completingNoStart', { status: 'COMPLETING', createdAt: ago(40 * minute), updatedAt: ago(20 * minute), expiresAt: ago(-3 * hour) });
    await session('completing14', { status: 'COMPLETING', operationStartedAt: ago(14 * minute), createdAt: ago(20 * minute), expiresAt: ago(-3 * hour) });
    await session('completed', { status: 'COMPLETED', completedAt: ago(hour), createdAt: ago(2 * hour), expiresAt: ago(-2 * hour) });
    await session('aborted', { status: 'ABORTED', createdAt: ago(3 * hour), expiresAt: ago(-hour) });
    await session('yesterday', { status: 'COMPLETED', completedAt: ago(25 * hour), createdAt: ago(25 * hour), expiresAt: ago(21 * hour) });

    // Webhook deliveries.
    await prisma.providerWebhookEvent.createMany({ data: ([['3h', 3 * hour, null], ['11m', 11 * minute, null], ['9m', 9 * minute, null],
      ['processed', 2 * hour, hour], ['25h', 25 * hour, null], ['processedLater', hour, -hour]] as [string, number, number | null][])
      .map(([label, received, processed]) => ({ deliveryId: id(`webhook-${label}`), provider: 'POSTPROXY', type: 'platform_post.published',
        receivedAt: ago(received), processedAt: processed === null ? null : ago(processed) })) });

    // Support threads.
    await thread('alpha', 'WAITING_TEAM', ago(14 * hour), [{ sender: 'MEMBER', at: ago(30 * hour) }, { sender: 'TEAM', at: ago(20 * hour) },
      { sender: 'MEMBER', at: ago(15 * hour) }, { sender: 'MEMBER', at: ago(14 * hour) }]);
    await thread('beta', 'WAITING_TEAM', ago(3 * hour - 1000), [{ sender: 'MEMBER', at: ago(3 * hour) }, { sender: 'BOT', at: ago(3 * hour - 1000) }]);
    await thread('gamma', 'WAITING_MEMBER', ago(2 * hour), [{ sender: 'MEMBER', at: ago(3 * hour) }, { sender: 'TEAM', at: ago(2 * hour) }]);
    await thread('delta', 'WAITING_TEAM', ago(-hour), [{ sender: 'MEMBER', at: ago(hour) }, { sender: 'MEMBER', at: ago(-hour) }]);

    // Post media retention.
    await post('media25h', 'alpha', { status: 'PUBLISHED', selectedPlatforms: ['TIKTOK'], mediaDeletedAt: ago(25 * hour), createdAt: ago(10 * day) });
    await post('media23h', 'alpha', { status: 'PUBLISHED', mediaDeletedAt: ago(23 * hour), createdAt: ago(10 * day) });
    await post('mediaPurged', 'alpha', { status: 'PUBLISHED', mediaDeletedAt: ago(5 * day), mediaPurgedAt: ago(4 * day), createdAt: ago(10 * day) });
    await post('mediaPurgedLater', 'alpha', { status: 'PUBLISHED', selectedPlatforms: ['THREADS'], mediaDeletedAt: ago(4 * day),
      mediaPurgedAt: ago(-hour), createdAt: ago(10 * day) });
    await prisma.releasedPostMedia.createMany({ data: [
      { id: id('released-claimed'), userId: users.beta, storageKey: 'fixture/released-1.mp4', releasedAt: ago(3 * day), claimedAt: ago(30 * hour) },
      { id: id('released-waiting'), userId: users.beta, storageKey: 'fixture/released-2.mp4', releasedAt: ago(day) }] });

    // Operator account deletions.
    await prisma.adminAccountDeletion.createMany({ data: ([['gamma', users.gamma, 'PENDING', 2 * hour, null], ['gone', id('gone'), 'PENDING', 30 * hour, null],
      ['done', users.delta, 'COMPLETED', 5 * hour, 4 * hour], ['fresh', users.delta, 'PENDING', 59 * minute, null]] as [string, string, string, number, number | null][])
      .map(([label, userId, status, created, completed]) => ({ requestId: id(`deletion-${label}`), actorId: 'fixture-owner', userId,
        reason: 'fixture', intentHash: 'fixture', status, createdAt: ago(created), completedAt: completed === null ? null : ago(completed) })) });

    // Final results.
    await result('d1', 'TIKTOK', { status: 'PUBLISHED', publishedAt: ago(hour), statsCheckedAt: ago(10 * minute), updatedAt: ago(minute) });
    await result('d2', 'TIKTOK', { status: 'PUBLISHED', publishedAt: ago(3 * day), statsCheckedAt: ago(5 * minute), updatedAt: ago(5 * minute) });
    await result('d3', 'TIKTOK', { status: 'FAILED', updatedAt: ago(2 * hour),
      errorMessage: 'TikTok did not accept this post. Check the TikTok account and the video before trying again.' });
    await result('d4', 'YOUTUBE_SHORTS', { status: 'FAILED', updatedAt: ago(23 * hour) });
    await result('d5', 'YOUTUBE_SHORTS', { status: 'FAILED', updatedAt: ago(2 * day) });
    await result('d6', 'INSTAGRAM_REELS', { status: 'PUBLISHED', updatedAt: ago(30 * minute) });
    await result('d7', 'THREADS', { status: 'PUBLISHED', publishedAt: ago(8 * day), updatedAt: ago(8 * day) });
    await result('d8', 'FACEBOOK_REELS', { status: 'FAILED', updatedAt: ago(-hour) });
    await result('d9', 'TIKTOK', { status: 'PUBLISHED', publishedAt: ago(day), updatedAt: ago(day) });
    await result('d10', 'TIKTOK', { status: 'PUBLISHED', publishedAt: ago(2 * day), statsCheckedAt: ago(-hour), updatedAt: ago(2 * day) });
    await result('d11', 'TIKTOK', { status: 'PUBLISHED', publishedAt: ago(50 * day), statsCheckedAt: ago(40 * day), updatedAt: ago(40 * day) });
    // A reminder post (2026-12-18): its rows on the reminder platforms are
    // the member's own answers, never deliveries, and never break the read.
    await post('reminder', 'alpha', { status: 'PARTIAL_PUBLISHED', selectedPlatforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'],
      publishProvider: 'REMINDER', createdAt: ago(10 * day) });
    await publish('reminder', 'INSTAGRAM_PERSONAL', { status: 'PUBLISHED', deliveryProvider: 'REMINDER', publishedAt: ago(hour),
      createdAt: ago(10 * day), updatedAt: ago(hour) });
    await publish('reminder', 'FACEBOOK_GROUP', { status: 'FAILED', deliveryProvider: 'REMINDER', createdAt: ago(10 * day),
      updatedAt: ago(hour) });

    // Group cleanup events.
    await prisma.socialGroupCleanupEvent.createMany({ data: ([['w1', 'WARNED', day], ['w6', 'WARNED', 6 * day], ['r2', 'REMOVED', 2 * day],
      ['r8', 'REMOVED', 8 * day], ['wLater', 'WARNED', -hour]] as [string, string, number][]).map(([label, action, ms]) =>
      ({ id: id(`cleanup-${label}`), userId: users.alpha, setNumber: 1, action, reason: 'INACTIVE_FREE_ACCOUNT', createdAt: ago(ms) })) });
  });
  afterAll(async () => {
    try {
      await prisma.adminAccountDeletion.deleteMany({ where: { requestId: { startsWith: prefix } } });
      await prisma.providerWebhookEvent.deleteMany({ where: { deliveryId: { startsWith: prefix } } });
      await prisma.postProxyPendingDelete.deleteMany({ where: { providerPostId: { startsWith: prefix } } });
      if (ownedUsers.length) {
        await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: ownedUsers } } });
        await prisma.user.deleteMany({ where: { id: { in: ownedUsers } } });
      }
    } finally { await prisma.$disconnect(); }
  });

  const email = (label: string) => `${users[label]}@example.test`;
  const expected = (): HealthSnapshot => ({
    asOf: asOf.toISOString(),
    scheduled: { count: 3, items: [
      { at: iso(70 * minute), userId: users.alpha, email: email('alpha'), platforms: ['YOUTUBE_SHORTS'] },
      { at: iso(30 * minute), userId: users.alpha, email: email('alpha'), platforms: ['TIKTOK', 'FACEBOOK_REELS'] },
      { at: iso(11 * minute), userId: users.alpha, email: email('alpha'), platforms: ['TIKTOK', 'INSTAGRAM_REELS'] }] },
    publishing: { count: 3, items: [
      { at: iso(4 * hour), userId: users.beta, email: email('beta'), platforms: ['INSTAGRAM_REELS'] },
      { at: iso(45 * minute), userId: users.alpha, email: email('alpha'), platforms: ['YOUTUBE_SHORTS'] },
      { at: iso(31 * minute), userId: users.alpha, email: email('alpha'), platforms: ['TIKTOK'] }] },
    retrying: { count: 2, items: [
      { at: iso(2 * day), userId: users.alpha, email: email('alpha'), platforms: ['TIKTOK'], attempts: 3 },
      { at: iso(day), userId: users.alpha, email: email('alpha'), platforms: ['TIKTOK'], attempts: 5 }] },
    providerDeletes: { count: 2, oldest: iso(30 * hour) },
    uploads: { count: 3, items: [
      { at: iso(61 * minute), userId: users.alpha, email: email('alpha'), stage: 'UPLOADING' },
      { at: iso(20 * minute), userId: users.alpha, email: email('alpha'), stage: 'COMPLETING' },
      { at: iso(16 * minute), userId: users.alpha, email: email('alpha'), stage: 'COMPLETING' }] },
    webhooks: { count: 3, oldest: iso(3 * hour) },
    support: { count: 3, items: [
      { at: iso(15 * hour), userId: users.alpha, email: email('alpha') },
      { at: iso(3 * hour - 1000), userId: users.beta, email: email('beta') },
      { at: iso(hour), userId: users.delta, email: email('delta') }] },
    media: { count: 3, items: [
      { at: iso(4 * day), userId: users.alpha, email: email('alpha'), source: 'POST', platforms: ['THREADS'] },
      { at: iso(30 * hour), userId: users.beta, email: email('beta'), source: 'CANCELLED_POST', platforms: [] },
      { at: iso(25 * hour), userId: users.alpha, email: email('alpha'), source: 'POST', platforms: ['TIKTOK'] }] },
    accountDeletions: { count: 3, items: [
      { at: iso(30 * hour), userId: null, email: null, source: 'ADMIN' },
      { at: iso(3 * hour), userId: users.beta, email: email('beta'), source: 'MEMBER' },
      { at: iso(2 * hour), userId: users.gamma, email: email('gamma'), source: 'ADMIN' }] },
    deliveries: [
      { platform: 'TIKTOK', published24h: 1, failed24h: 1, published7d: 4, failed7d: 1 },
      { platform: 'YOUTUBE_SHORTS', published24h: 0, failed24h: 1, published7d: 0, failed7d: 2 },
      { platform: 'INSTAGRAM_REELS', published24h: 1, failed24h: 0, published7d: 1, failed7d: 0 }],
    failedMessages24h: ['TikTok did not accept this post. Check the TikTok account and the video before trying again.', null],
    groupCleanup7d: { warned: 2, removed: 1 },
    statsCheckedAt: iso(5 * minute),
    uploads24h: { completed: 1, total: 7 }
  });
  const byPlatform = (snapshot: HealthSnapshot) => ({ ...snapshot,
    deliveries: [...snapshot.deliveries].sort((a, b) => a.platform < b.platform ? -1 : 1) });

  it('reads every check with the writer rules, the thresholds and the as-of bound applied', async () => {
    // The scoped reads see this suite's rows only, whatever other suites hold.
    const seen = await scoped().$transaction(async tx => tx.$queryRaw<{ posts: number; users: number }[]>`
      SELECT (SELECT count(*)::int FROM "Post") AS posts, (SELECT count(*)::int FROM "User") AS users`);
    expect(seen).toEqual([{ posts: Object.keys(posts).length, users: ownedUsers.length }]);
    const snapshot = await createPrismaHealthSource(scoped()).read(asOf);
    expect(byPlatform(snapshot)).toEqual(byPlatform(expected()));
    expect(JSON.stringify(snapshot)).not.toMatch(/NaN|Infinity/);
  });

  it('turns the read into the expected levels and texts', async () => {
    const figures = computeHealthReport(await createPrismaHealthSource(scoped()).read(asOf));
    expect(Object.fromEntries(figures.checks.map(c => [c.id, c.level]))).toEqual({ scheduled: 'PROBLEM', publishing: 'PROBLEM',
      failures: 'OK', retrying: 'WATCH', providerDeletes: 'WATCH', uploads: 'WATCH', webhooks: 'PROBLEM', support: 'WATCH',
      media: 'PROBLEM', accountDeletions: 'PROBLEM' });
    expect(figures.overall).toEqual({ level: 'PROBLEM', watch: 4, problem: 5 });
    expect(figures.checks[0].items[1]).toEqual({ text: 'TikTok, Facebook Reels · ช้าไป 30 นาที', at: iso(30 * minute),
      userId: users.alpha, email: email('alpha') });
    expect(figures.deliveries[0]).toEqual({ platform: 'ALL', published24h: 2, failed24h: 2, successPercent24h: 50,
      published7d: 5, failed7d: 3, successPercent7d: 62.5 });
    expect(figures.deliveries.map(d => d.platform)).toEqual(['ALL', 'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
    expect(figures.failureReasons).toEqual([{ reason: 'TikTok ไม่รับโพสต์ ตรวจบัญชี TikTok และคลิปก่อนลองใหม่', count: 1 },
      { reason: 'ไม่มีสาเหตุที่ยืนยันได้จากข้อมูลที่บันทึก ตรวจผลในแอปและช่องทางก่อนส่งซ้ำ', count: 1 }]);
    expect(figures.failureReasonsSampled).toBe(false);
    expect(figures.info.map(i => i.value)).toEqual(['เตือน 2 ครั้ง · ถอด 1 ครั้ง', 'ดึงล่าสุด', 'สำเร็จ 1 จาก 7 ครั้ง']);
  });

  it('gives identical results under the UTC, Asia/Bangkok and America/Los_Angeles session time zones', async () => {
    const zones: string[] = [];
    const utc = await createPrismaHealthSource(scoped('UTC', zones)).read(asOf);
    const bangkok = await createPrismaHealthSource(scoped('Asia/Bangkok', zones)).read(asOf);
    const losAngeles = await createPrismaHealthSource(scoped('America/Los_Angeles', zones)).read(asOf);
    expect(zones).toEqual(['UTC', 'Asia/Bangkok', 'America/Los_Angeles']);
    expect(byPlatform(bangkok)).toEqual(byPlatform(utc));
    expect(byPlatform(losAngeles)).toEqual(byPlatform(utc));
  });

  it('moves with asOf: an hour earlier the newest rows have not arrived or are not late yet', async () => {
    const earlier = new Date(asOf.getTime() - hour);
    const snapshot = await createPrismaHealthSource(scoped()).read(earlier);
    expect(snapshot.asOf).toBe(earlier.toISOString());
    // postNow70 is exactly 10 minutes late (not more); the other posts are not due yet or not created yet.
    expect(snapshot.scheduled).toEqual({ count: 0, items: [] });
    // Only the accepted Instagram row is over 30 minutes past its time.
    expect(snapshot.publishing).toEqual({ count: 1, items: [
      { at: iso(4 * hour), userId: users.beta, email: email('beta'), platforms: ['INSTAGRAM_REELS'] }] });
    // The 3-hour delivery only: the 2-hour one was processed exactly then, the others are too new or too old.
    expect(snapshot.webhooks).toEqual({ count: 1, oldest: iso(3 * hour) });
    expect(snapshot.providerDeletes).toEqual({ count: 2, oldest: iso(30 * hour) });
  });

  it('reads the real tables with at least this suite rows and never writes', async () => {
    const before = await prisma.post.count({ where: { id: { startsWith: prefix } } });
    const all = await createPrismaHealthSource(prisma).read(asOf);
    const mine = expected();
    for (const key of ['scheduled', 'publishing', 'retrying', 'uploads', 'support', 'media', 'accountDeletions'] as const) {
      expect(all[key].count, key).toBeGreaterThanOrEqual(mine[key].count);
      expect(all[key].items.length, key).toBeLessThanOrEqual(10);
    }
    for (const key of ['providerDeletes', 'webhooks'] as const) expect(all[key].count, key).toBeGreaterThanOrEqual(mine[key].count);
    expect(all.uploads24h.total).toBeGreaterThanOrEqual(mine.uploads24h.total);
    expect(await prisma.post.count({ where: { id: { startsWith: prefix } } })).toBe(before);
  });
});
