import { randomUUID } from 'node:crypto';
import { PrismaClient, type Prisma } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPrismaCostSettingsStore, createPrismaCostUsageSource } from './adminCostStore.js';
import { defaultCostSettings, type CostSettings, type CostUsageRow } from './adminCosts.js';

// This suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin cost tests require the dedicated loopback fixture database on port 55439');
  }
}

const t = (iso: string) => new Date(iso);
describe.skipIf(!databaseUrl).sequential('admin cost usage and settings on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const prefix = `admin-cost-${randomUUID()}`;
  const id = (label: string) => `${prefix}-${label}`;
  const ownedUsers: string[] = [];
  const window = { from: t('2026-10-01T00:00:00.000Z'), until: t('2026-11-01T00:00:00.000Z') };
  const asOf = t('2026-11-15T12:00:00.000Z');
  const user = async (label: string, data: Partial<Prisma.UserCreateManyInput> = {}) => {
    const userId = id(label); ownedUsers.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test`,
      displayName: label, createdAt: t('2026-09-01T00:00:00.000Z'), ...data } });
    return userId;
  };
  const post = async (userId: string, createdAt: Date, publishProvider: string | null,
    publishes: { platform: 'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS' | 'FACEBOOK_REELS'; status: 'PUBLISHED' | 'FAILED' | 'PENDING' | 'PUBLISHING'; createdAt: Date }[]) => {
    const created = await prisma.post.create({ data: { userId, caption: 'Synthetic cost fixture', videoS3Key: 'fixture/not-uploaded.mp4',
      selectedPlatforms: publishes.map(p => p.platform), status: 'PUBLISHED', createdAt, publishProvider } });
    if (publishes.length) await prisma.platformPublish.createMany({ data: publishes.map(p => ({ postId: created.id, ...p })) });
  };
  const uploads = async (ownerId: string, sessions: { status: 'COMPLETED' | 'UPLOADING' | 'ABORTED' | 'COMPLETING'; sizeBytes: number; createdAt: Date }[]) => {
    await prisma.managedUploadOwner.create({ data: { ownerId } });
    await prisma.managedUploadSession.createMany({ data: sessions.map((s, index) => {
      const key = `${ownerId}-upload-${index}`;
      return { id: key, ownerId, storageUploadId: key, videoS3Key: `fixture/${key}.mp4`, fileName: 'clip.mp4', contentType: 'video/mp4',
        sizeBytes: s.sizeBytes, partSizeBytes: 8 * 1024 * 1024, partCount: 1, status: s.status, expiresAt: t('2026-12-01T00:00:00.000Z'),
        createdAt: s.createdAt, ...(s.status === 'COMPLETED' ? { completedAt: s.createdAt } : {}) };
    }) });
  };
  const support = async (userId: string, messages: { sender: 'MEMBER' | 'TEAM' | 'BOT'; createdAt: Date }[]) => {
    await prisma.supportThread.create({ data: { userId, status: 'WAITING_MEMBER', lastSender: 'BOT', lastMessageId: `${userId}-m0`,
      lastPreview: 'fixture', lastMessageAt: t('2026-10-10T00:00:00.000Z'), createdAt: t('2026-10-01T00:00:00.000Z'), updatedAt: t('2026-10-10T00:00:00.000Z') } });
    await prisma.supportMessage.createMany({ data: messages.map((m, index) => ({ id: `${userId}-m${index}`, userId, sender: m.sender,
      authorId: m.sender === 'TEAM' ? 'fixture-owner' : null, body: 'fixture', createdAt: m.createdAt })) });
  };
  const ids: Record<string, string> = {};
  const mine = (rows: CostUsageRow[]) => new Map(rows.filter(r => r.userId.startsWith(prefix)).map(r => [r.userId, r]));
  // Runs every snapshot transaction of the usage source in one session time zone.
  const inZone = (zone: string, seen: string[]) => new Proxy(prisma, { get(target, property) {
    if (property === '$transaction') {
      return (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) =>
        target.$transaction(async tx => {
          await tx.$executeRawUnsafe(`SET LOCAL TIME ZONE '${zone}'`);
          seen.push((await tx.$queryRaw<{ zone: string }[]>`SELECT current_setting('TimeZone') AS zone`)[0].zone);
          return operation(tx);
        }, options);
    }
    const value = Reflect.get(target, property, target);
    return typeof value === 'function' ? value.bind(target) : value;
  } }) as PrismaClient;

  beforeAll(async () => {
    await prisma.adminCostSetting.deleteMany({ where: { id: 'global' } });
    // STARTER with every kind of usage, exactly on and around the window edges.
    ids.rich = await user('rich');
    await prisma.subscription.create({ data: { userId: ids.rich, plan: 'STARTER', status: 'ACTIVE' } });
    await prisma.postProxyProfileGroup.createMany({ data: [1, 2].map(setNumber => ({ userId: ids.rich, setNumber, groupId: `${ids.rich}-group-${setNumber}` })) });
    await prisma.extraAccountSetSubscription.create({ data: { userId: ids.rich, productId: 'postdee_extra_sets_3_monthly', boughtSets: 3,
      status: 'ACTIVE', periodEnd: t('2026-12-01T00:00:00.000Z'), store: 'PLAY_STORE', environment: 'SANDBOX' } });
    await prisma.realClipCaptionUsage.createMany({ data: ['2026-09-30T23:59:59.999Z', '2026-10-01T00:00:00.000Z', '2026-10-31T23:59:59.999Z',
      '2026-11-01T00:00:00.000Z'].map(at => ({ userId: ids.rich, monthKey: at.slice(0, 7), createdAt: t(at) })) });
    await post(ids.rich, t('2026-10-05T00:00:00.000Z'), 'POSTPROXY', [
      { platform: 'TIKTOK', status: 'PUBLISHED', createdAt: t('2026-10-05T00:00:00.000Z') },
      { platform: 'YOUTUBE_SHORTS', status: 'PUBLISHED', createdAt: t('2026-10-01T00:00:00.000Z') },
      { platform: 'INSTAGRAM_REELS', status: 'FAILED', createdAt: t('2026-10-05T00:00:00.000Z') },
      { platform: 'FACEBOOK_REELS', status: 'PENDING', createdAt: t('2026-10-05T00:00:00.000Z') }]);
    await post(ids.rich, t('2026-10-07T00:00:00.000Z'), null, [
      { platform: 'TIKTOK', status: 'PUBLISHED', createdAt: t('2026-11-01T00:00:00.000Z') },
      { platform: 'YOUTUBE_SHORTS', status: 'PUBLISHED', createdAt: t('2026-10-31T23:59:59.999Z') },
      { platform: 'INSTAGRAM_REELS', status: 'PUBLISHING', createdAt: t('2026-10-08T00:00:00.000Z') }]);
    await post(ids.rich, t('2026-09-20T00:00:00.000Z'), 'POSTPROXY', [
      { platform: 'TIKTOK', status: 'PUBLISHED', createdAt: t('2026-09-30T23:59:59.999Z') }]);
    await uploads(ids.rich, [
      { status: 'COMPLETED', sizeBytes: 100, createdAt: t('2026-10-10T00:00:00.000Z') },
      { status: 'COMPLETED', sizeBytes: 50, createdAt: t('2026-10-01T00:00:00.000Z') },
      { status: 'UPLOADING', sizeBytes: 1000, createdAt: t('2026-10-10T00:00:00.000Z') },
      { status: 'ABORTED', sizeBytes: 2000, createdAt: t('2026-10-10T00:00:00.000Z') },
      { status: 'COMPLETING', sizeBytes: 3000, createdAt: t('2026-10-10T00:00:00.000Z') },
      { status: 'COMPLETED', sizeBytes: 5000, createdAt: t('2026-11-01T00:00:00.000Z') }]);
    await support(ids.rich, [
      { sender: 'MEMBER', createdAt: t('2026-10-02T00:00:00.000Z') }, { sender: 'BOT', createdAt: t('2026-10-02T00:00:01.000Z') },
      { sender: 'TEAM', createdAt: t('2026-10-03T00:00:00.000Z') }, { sender: 'BOT', createdAt: t('2026-10-31T23:59:59.999Z') },
      { sender: 'BOT', createdAt: t('2026-11-01T00:00:00.000Z') }]);
    // A lapsed PRO purchase is BASIC now; its extra sets ended before asOf. Active by lastActiveAt only.
    ids.expired = await user('expired', { lastActiveAt: t('2026-10-15T00:00:00.000Z') });
    await prisma.subscription.create({ data: { userId: ids.expired, plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: t('2026-11-10T00:00:00.000Z') } });
    await prisma.extraAccountSetSubscription.create({ data: { userId: ids.expired, productId: 'postdee_extra_sets_2_monthly', boughtSets: 2,
      status: 'ACTIVE', periodEnd: t('2026-11-10T00:00:00.000Z'), store: 'PLAY_STORE', environment: 'SANDBOX' } });
    // A canceled purchase is BASIC; non-ACTIVE extra sets count 0; activity after the window does not count.
    ids.canceled = await user('canceled', { lastActiveAt: t('2026-11-01T00:00:00.000Z') });
    await prisma.subscription.create({ data: { userId: ids.canceled, plan: 'PRO', status: 'CANCELED' } });
    await prisma.extraAccountSetSubscription.create({ data: { userId: ids.canceled, productId: 'postdee_extra_sets_1_monthly', boughtSets: 1,
      status: 'BILLING_ISSUE', periodEnd: null, store: 'PLAY_STORE', environment: 'SANDBOX' } });
    await prisma.postProxyProfileGroup.create({ data: { userId: ids.canceled, setNumber: 1, groupId: `${ids.canceled}-group-1` } });
    // BUSINESS until a later date with open-ended extra sets; active through an AI caption only.
    ids.business = await user('business');
    await prisma.subscription.create({ data: { userId: ids.business, plan: 'BUSINESS', status: 'ACTIVE', currentPeriodEnd: t('2026-12-31T00:00:00.000Z') } });
    await prisma.extraAccountSetSubscription.create({ data: { userId: ids.business, productId: 'postdee_extra_sets_9_monthly', boughtSets: 9,
      status: 'ACTIVE', periodEnd: null, store: 'APP_STORE', environment: 'SANDBOX' } });
    await prisma.realClipCaptionUsage.create({ data: { userId: ids.business, monthKey: '2026-10', createdAt: t('2026-10-20T00:00:00.000Z') } });
    // Active through a completed upload only; the total passes the 32-bit range.
    ids.uploader = await user('uploader');
    await uploads(ids.uploader, [{ status: 'COMPLETED', sizeBytes: 2_000_000_000, createdAt: t('2026-10-03T00:00:00.000Z') },
      { status: 'COMPLETED', sizeBytes: 2_000_000_000, createdAt: t('2026-10-04T00:00:00.000Z') }]);
    // Active through a post without any delivery.
    ids.poster = await user('poster');
    await post(ids.poster, t('2026-10-31T12:00:00.000Z'), null, []);
    // lastActiveAt exactly at the start counts; exactly at the end does not.
    ids.edgeStart = await user('edge-start', { lastActiveAt: window.from });
    ids.edgeEnd = await user('edge-end', { lastActiveAt: window.until });
    // Joined just before the end is a member; joined at the end is not.
    ids.lastSecond = await user('last-second', { createdAt: t('2026-10-31T23:59:59.999Z') });
    ids.tooLate = await user('too-late', { createdAt: window.until });
  });
  afterAll(async () => {
    try {
      if (ownedUsers.length) {
        await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: ownedUsers } } });
        await prisma.user.deleteMany({ where: { id: { in: ownedUsers } } });
      }
      await prisma.adminCostSetting.deleteMany({ where: { id: 'global' } });
    } finally { await prisma.$disconnect(); }
  });

  const base = { displayName: null, groups: 0, extraSets: 0, captionCredits: 0, freeDeliveries: 0, paidDeliveries: 0, uploadBytes: 0, botReplies: 0 };
  const expected = (): CostUsageRow[] => ([
    { ...base, userId: ids.rich, displayName: 'rich', plan: 'STARTER', active: true, groups: 2, extraSets: 3, captionCredits: 2,
      freeDeliveries: 1, paidDeliveries: 2, uploadBytes: 150, botReplies: 2 },
    { ...base, userId: ids.expired, displayName: 'expired', plan: 'BASIC', active: true },
    { ...base, userId: ids.canceled, displayName: 'canceled', plan: 'BASIC', active: false, groups: 1 },
    { ...base, userId: ids.business, displayName: 'business', plan: 'BUSINESS', active: true, extraSets: 9, captionCredits: 1 },
    { ...base, userId: ids.uploader, displayName: 'uploader', plan: 'BASIC', active: true, uploadBytes: 4_000_000_000 },
    { ...base, userId: ids.poster, displayName: 'poster', plan: 'BASIC', active: true },
    { ...base, userId: ids.edgeStart, displayName: 'edge-start', plan: 'BASIC', active: true },
    { ...base, userId: ids.edgeEnd, displayName: 'edge-end', plan: 'BASIC', active: false },
    { ...base, userId: ids.lastSecond, displayName: 'last-second', plan: 'BASIC', active: false }
  ] satisfies Omit<CostUsageRow, 'email'>[]).map(r => ({ ...r, email: `${r.userId}@example.test` }));

  it('reads one row per member with the window, status, provider and plan rules applied', async () => {
    const read = await createPrismaCostUsageSource(prisma).read(window, asOf);
    expect(read.asOf).toBe(asOf.toISOString());
    const rows = mine(read.rows);
    expect(rows.has(ids.tooLate)).toBe(false);
    for (const want of expected()) expect(rows.get(want.userId), want.displayName ?? '').toEqual(want);
    expect(rows.size).toBe(expected().length);
    const order = read.rows.map(r => r.userId);
    expect([...order].sort()).toEqual(order);
    expect(read.rows.every(r => Object.values(r).every(v => typeof v !== 'bigint'))).toBe(true);
  });

  it('gives identical results under the UTC and Asia/Bangkok session time zones', async () => {
    const zones: string[] = [];
    const utc = await createPrismaCostUsageSource(inZone('UTC', zones)).read(window, asOf);
    const bangkok = await createPrismaCostUsageSource(inZone('Asia/Bangkok', zones)).read(window, asOf);
    const losAngeles = await createPrismaCostUsageSource(inZone('America/Los_Angeles', zones)).read(window, asOf);
    expect(zones).toEqual(['UTC', 'Asia/Bangkok', 'America/Los_Angeles']);
    expect(mine(bangkok.rows)).toEqual(mine(utc.rows));
    expect(mine(losAngeles.rows)).toEqual(mine(utc.rows));
    expect([...mine(utc.rows).values()]).toEqual(expected().sort((a, b) => a.userId < b.userId ? -1 : 1));
  });

  it('reads a later window without the earlier usage and never writes', async () => {
    const november = await createPrismaCostUsageSource(prisma).read({ from: window.until, until: asOf }, asOf);
    const rows = mine(november.rows);
    expect(rows.get(ids.tooLate)).toMatchObject({ active: false });
    // Edge rows at exactly 2026-11-01 belong to November.
    expect(rows.get(ids.rich)).toMatchObject({ captionCredits: 1, freeDeliveries: 1, paidDeliveries: 0, uploadBytes: 5000, botReplies: 1, active: true });
    expect(rows.get(ids.canceled)).toMatchObject({ active: true });
    expect(rows.get(ids.edgeEnd)).toMatchObject({ active: true });
    expect(rows.get(ids.uploader)).toMatchObject({ uploadBytes: 0, active: false });
  });

  it('stores settings with an optimistic version that concurrent saves cannot both pass', async () => {
    const store = createPrismaCostSettingsStore(prisma, () => t('2026-11-15T12:00:00.000Z'));
    expect(await store.read()).toEqual({ settings: defaultCostSettings, saved: false, version: 0, updatedAt: null });
    const first: CostSettings = { ...structuredClone(defaultCostSettings), thbPerUsd: 35 };
    expect(await store.save({ expectedVersion: 0, settings: first, actorId: 'owner-a' }))
      .toEqual({ settings: first, saved: true, version: 1, updatedAt: '2026-11-15T12:00:00.000Z' });
    expect(await store.read()).toEqual({ settings: first, saved: true, version: 1, updatedAt: '2026-11-15T12:00:00.000Z' });
    expect(await prisma.adminCostSetting.findUnique({ where: { id: 'global' } })).toMatchObject({ updatedBy: 'owner-a', version: 1 });
    await expect(store.save({ expectedVersion: 0, settings: first, actorId: 'owner-b' })).rejects.toMatchObject({ code: 'ADMIN_COSTS_CHANGED', status: 409 });
    await expect(store.save({ expectedVersion: 2, settings: first, actorId: 'owner-b' })).rejects.toMatchObject({ code: 'ADMIN_COSTS_CHANGED' });

    // Ten concurrent saves of version 1: exactly one wins.
    const racers = await Promise.allSettled(Array.from({ length: 10 }, (_, i) =>
      store.save({ expectedVersion: 1, settings: { ...first, thbPerUsd: 36 + i }, actorId: `racer-${i}` })));
    const won = racers.filter(r => r.status === 'fulfilled');
    expect(won).toHaveLength(1);
    expect(racers.filter(r => r.status === 'rejected').every(r => (r.reason as { code?: string }).code === 'ADMIN_COSTS_CHANGED')).toBe(true);
    const winner = (won[0] as PromiseFulfilledResult<{ settings: CostSettings }>).value.settings.thbPerUsd;
    expect(await store.read()).toMatchObject({ version: 2, settings: { thbPerUsd: winner } });

    // Ten concurrent first saves on an empty table: exactly one creates the row.
    await prisma.adminCostSetting.deleteMany({ where: { id: 'global' } });
    const creators = await Promise.allSettled(Array.from({ length: 10 }, (_, i) =>
      store.save({ expectedVersion: 0, settings: { ...first, vatPercent: i }, actorId: `creator-${i}` })));
    expect(creators.filter(r => r.status === 'fulfilled')).toHaveLength(1);
    expect(creators.filter(r => r.status === 'rejected').every(r => (r.reason as { code?: string }).code === 'ADMIN_COSTS_CHANGED')).toBe(true);
    expect(await store.read()).toMatchObject({ version: 1, saved: true });
  }, 30_000);

  it('treats a stored row that no longer validates as not saved and lets the next save replace it', async () => {
    const store = createPrismaCostSettingsStore(prisma, () => t('2026-11-16T00:00:00.000Z'));
    await prisma.adminCostSetting.upsert({ where: { id: 'global' },
      create: { id: 'global', settings: { thbPerUsd: 'old', retired: true }, version: 7, updatedBy: 'owner-a', updatedAt: t('2026-11-01T00:00:00.000Z') },
      update: { settings: { thbPerUsd: 'old', retired: true }, version: 7 } });
    expect(await store.read()).toEqual({ settings: defaultCostSettings, saved: false, version: 7, updatedAt: null });
    await expect(store.save({ expectedVersion: 0, settings: defaultCostSettings, actorId: 'owner-a' })).rejects.toMatchObject({ code: 'ADMIN_COSTS_CHANGED' });
    expect(await store.save({ expectedVersion: 7, settings: defaultCostSettings, actorId: 'owner-a' })).toMatchObject({ saved: true, version: 8 });
    await expect(prisma.adminCostSetting.create({ data: { id: 'other', settings: {}, version: 1, updatedBy: 'x', updatedAt: asOf } })).rejects.toThrow();
  });
});
