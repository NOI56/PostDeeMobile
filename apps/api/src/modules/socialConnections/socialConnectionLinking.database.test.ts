import { createHash, randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import {
  createPrismaSocialConnectionRepository,
  type PrismaSocialConnectionClient
} from './prismaSocialConnectionRepository.js';
import {
  createPrismaTikTokCredentialStore,
  type PrismaTikTokCredentialDelegate
} from '../tikTok/tikTokCredentialStore.js';

// This opt-in suite must never access an application or hosted database.
const databaseUrl = process.env.POSTDEE_SOCIAL_LINKING_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
    url.port !== '55482' || url.pathname !== '/postdee_batch2_test') {
    throw new Error('Social linking DB tests require the dedicated loopback fixture on port 55482');
  }
}

describe.skipIf(!databaseUrl).sequential('social linking real PostgreSQL transactions', () => {
  const prisma = new PrismaClient({ datasources: {
    db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55482/postdee_batch2_test' }
  } });
  const store = createPrismaSocialConnectionRepository({
    prisma: prisma as unknown as PrismaSocialConnectionClient
  });
  const userIds: string[] = [];
  const member = async () => {
    const userId = `social-fixture-${randomUUID()}`;
    userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };
  const attempt = async (userId: string, overrides: { expiresAt?: string; baselineIntegrationIds?: string[] } = {}) => {
    const input = { userId, platform: 'TIKTOK' as const, profileId: `profile-${userId}`,
      nonceHash: createHash('sha256').update(randomUUID()).digest('hex'),
      expiresAt: new Date(Date.now() + 60_000).toISOString(), baselineIntegrationIds: ['seen-before'], ...overrides };
    await store.setProfileId({ userId, profileId: input.profileId });
    await store.beginConnectAttempt(input);
    return input;
  };
  const completion = (input: Awaited<ReturnType<typeof attempt>>, externalAccountId = `external-${randomUUID()}`) => ({
    userId: input.userId, platform: input.platform, profileId: input.profileId,
    nonceHash: input.nonceHash, now: new Date().toISOString(),
    integration: { postPeerAccountId: `integration-${randomUUID()}`, externalAccountId }
  });

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  it.each(['externalAccountId', 'postPeerAccountId'] as const)(
    'permits only one owner in a concurrent %s claim', async (identity) => {
      const owners = await Promise.all([member(), member()]);
      const shared = `shared-${randomUUID()}`;
      const results = await Promise.allSettled(owners.map((userId, index) => store.upsert({
        userId, platform: 'TIKTOK', postPeerAccountId: identity === 'postPeerAccountId' ? shared : `integration-${index}-${shared}`,
        externalAccountId: identity === 'externalAccountId' ? shared : `external-${index}-${shared}`
      })));
      expect(results.filter(result => result.status === 'fulfilled')).toHaveLength(1);
      expect(results.filter(result => result.status === 'rejected').map(result => result.reason.name))
        .toEqual(['SocialAccountAlreadyLinkedError']);
      expect(await prisma.socialConnection.count({ where: { userId: { in: owners } } })).toBe(1);
    }
  );

  it('consumes a nonce exactly once when completions race', async () => {
    const userId = await member();
    const pending = await attempt(userId);
    const input = completion(pending);
    const results = await Promise.all([
      store.completeConnectAttempt(input), store.completeConnectAttempt(input)
    ]);
    expect(results.filter(Boolean)).toHaveLength(1);
    expect(await store.getConnectAttempt(pending)).toBeUndefined();
    expect(await prisma.socialConnection.count({ where: { userId } })).toBe(1);
  });

  it('rolls back nonce consumption when the account belongs to another owner', async () => {
    const [owner, caller] = await Promise.all([member(), member()]);
    const externalAccountId = `owned-${randomUUID()}`;
    await store.upsert({ userId: owner, platform: 'TIKTOK', postPeerAccountId: `owned-integration-${randomUUID()}`, externalAccountId });
    const pending = await attempt(caller);
    await expect(store.completeConnectAttempt(completion(pending, externalAccountId)))
      .rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
    expect(await store.getConnectAttempt(pending)).toMatchObject({ nonceHash: pending.nonceHash });
    expect(await store.getConnection({ userId: caller, platform: 'TIKTOK' })).toBeUndefined();
    expect(await store.getConnection({ userId: owner, platform: 'TIKTOK' })).toMatchObject({ externalAccountId });
  });

  it('does not consume a replacement attempt using the stale nonce', async () => {
    const userId = await member();
    const oldAttempt = await attempt(userId);
    const replacement = await attempt(userId);
    expect(await store.completeConnectAttempt(completion(oldAttempt))).toBeUndefined();
    expect(await store.getConnectAttempt(replacement)).toMatchObject({ nonceHash: replacement.nonceHash });
    expect(await store.completeConnectAttempt(completion(replacement))).toMatchObject({ userId });
  });

  it.each(['expiry', 'profile', 'baseline'] as const)('refuses completion with invalid %s', async (invalid) => {
    const userId = await member();
    const pending = await attempt(userId, invalid === 'expiry' ? { expiresAt: new Date(Date.now() - 1000).toISOString() } : {});
    const input = completion(pending);
    if (invalid === 'profile') input.profileId = 'different-profile';
    if (invalid === 'baseline') input.integration.postPeerAccountId = 'seen-before';
    expect(await store.completeConnectAttempt(input)).toBeUndefined();
    expect(await store.getConnection({ userId, platform: 'TIKTOK' })).toBeUndefined();
  });

  it('respects a durable deleting-owner marker without creating an attempt', async () => {
    const userId = await member();
    await prisma.managedUploadOwner.create({ data: { ownerId: userId, status: 'DELETING' } });
    await expect(attempt(userId)).rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
    expect(await prisma.socialConnectAttempt.count({ where: { userId } })).toBe(0);
    expect((await prisma.managedUploadOwner.findUnique({ where: { ownerId: userId } }))?.status).toBe('DELETING');
  });

  it('cascades pending attempts when the owning user is deleted', async () => {
    const userId = await member();
    await attempt(userId);
    await prisma.user.delete({ where: { id: userId } });
    expect(await prisma.socialConnectAttempt.count({ where: { userId } })).toBe(0);
  });

  it('rejects stale maintenance after a newer connection completes without cancelling another attempt', async () => {
    const userId = await member();
    const old = await store.upsert({ userId, platform: 'TIKTOK', postPeerAccountId: `old-${randomUUID()}`, externalAccountId: `old-external-${randomUUID()}` });
    const pending = await attempt(userId);
    const disconnectSnapshot = await store.getDisconnectSnapshot({ userId, platform: 'TIKTOK' });
    expect(disconnectSnapshot).toEqual({ connection: old, nonceHash: pending.nonceHash });
    const replacement = await store.completeConnectAttempt(completion(pending));
    const nextAttempt = await attempt(userId);
    const stale = { userId, platform: 'TIKTOK' as const,
      expectedPostPeerAccountId: old.postPeerAccountId, expectedExternalAccountId: old.externalAccountId };
    expect(await store.reconcileExistingConnection({ ...stale, integration: {
      postPeerAccountId: old.postPeerAccountId, externalAccountId: old.externalAccountId, displayName: 'Stale'
    } })).toBeUndefined();
    expect(await store.reconcileExistingConnection(stale)).toBeUndefined();
    await store.cancelConnectAttempt({ userId, platform: 'TIKTOK', nonceHash: disconnectSnapshot.nonceHash });
    expect(await store.getConnection({ userId, platform: 'TIKTOK' })).toEqual(replacement);
    expect(await store.getConnectAttempt(nextAttempt)).toMatchObject({ nonceHash: nextAttempt.nonceHash });
  });

  it('conditionally removes the exact old binding while preserving a pending attempt', async () => {
    const userId = await member();
    const old = await store.upsert({ userId, platform: 'TIKTOK', postPeerAccountId: `old-${randomUUID()}` });
    const pending = await attempt(userId);
    await store.reconcileExistingConnection({ userId, platform: 'TIKTOK', expectedPostPeerAccountId: old.postPeerAccountId });
    expect(await store.getConnection({ userId, platform: 'TIKTOK' })).toBeUndefined();
    expect(await store.getConnectAttempt(pending)).toMatchObject({ nonceHash: pending.nonceHash });
    expect(await store.completeConnectAttempt(completion(pending))).toMatchObject({ userId });
  });

  const holderOf = async (externalAccountId: string) => {
    const holder = await store.findExternalAccountHolder!({ platform: 'TIKTOK', externalAccountId });
    if (!holder) throw new Error('holder missing');
    return { userId: holder.userId, connectionId: holder.id!, postPeerAccountId: holder.postPeerAccountId, externalAccountId };
  };
  const heldAccount = async () => {
    const holderId = await member();
    const externalAccountId = `held-${randomUUID()}`;
    await store.upsert({ userId: holderId, platform: 'TIKTOK', postPeerAccountId: `holder-${randomUUID()}`,
      externalAccountId, displayName: 'Welcome' });
    return { holderId, externalAccountId };
  };
  const transferInput = async (pending: Awaited<ReturnType<typeof attempt>>, externalAccountId: string) => ({
    ...completion(pending, externalAccountId),
    integration: { postPeerAccountId: `integration-${randomUUID()}`, externalAccountId },
    expectedHolder: await holderOf(externalAccountId)
  });

  it('moves a held account, removes the holder attempt and records the move in one transaction', async () => {
    const { holderId, externalAccountId } = await heldAccount();
    const holderAttempt = await attempt(holderId);
    const callerId = await member();
    const pending = await attempt(callerId);

    const result = await store.transferConnection!(await transferInput(pending, externalAccountId));

    expect(result).toMatchObject({ status: 'transferred', connection: { userId: callerId }, previous: { userId: holderId } });
    expect(await store.getConnection({ userId: holderId, platform: 'TIKTOK' })).toBeUndefined();
    expect(await store.getConnectAttempt(holderAttempt)).toBeUndefined();
    expect(await store.getConnectAttempt(pending)).toBeUndefined();
    expect(await store.getConnection({ userId: callerId, platform: 'TIKTOK' })).toMatchObject({ externalAccountId });
    expect(await store.listMovedAway!({ userId: holderId, since: new Date(Date.now() - 60_000).toISOString() }))
      .toEqual([{ platform: 'TIKTOK', displayName: 'Welcome', movedAt: expect.any(String) }]);
    expect(await prisma.socialConnectionTransfer.count({ where: { fromUserId: holderId, toUserId: callerId, kind: 'USER_TRANSFER' } })).toBe(1);
  });

  it('writes nothing when the holder no longer matches', async () => {
    const { holderId, externalAccountId } = await heldAccount();
    const callerId = await member();
    const pending = await attempt(callerId);
    const input = await transferInput(pending, externalAccountId);

    const result = await store.transferConnection!({ ...input,
      expectedHolder: { ...input.expectedHolder, postPeerAccountId: 'stale-integration' } });

    expect(result).toEqual({ status: 'holder_changed' });
    expect(await store.getConnection({ userId: holderId, platform: 'TIKTOK' })).toMatchObject({ externalAccountId });
    expect(await store.getConnectAttempt(pending)).toMatchObject({ nonceHash: pending.nonceHash });
    expect(await prisma.socialConnectionTransfer.count({ where: { fromUserId: holderId } })).toBe(0);
  });

  it('rolls the whole move back when another member claims the provider integration id', async () => {
    const { holderId, externalAccountId } = await heldAccount();
    const otherId = await member();
    const sharedIntegration = `shared-${randomUUID()}`;
    await store.upsert({ userId: otherId, platform: 'YOUTUBE_SHORTS', postPeerAccountId: sharedIntegration });
    const callerId = await member();
    const pending = await attempt(callerId);
    const input = await transferInput(pending, externalAccountId);

    await expect(store.transferConnection!({ ...input,
      integration: { ...input.integration, postPeerAccountId: sharedIntegration } }))
      .rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
    expect(await store.getConnection({ userId: holderId, platform: 'TIKTOK' })).toMatchObject({ externalAccountId });
    expect(await store.getConnectAttempt(pending)).toMatchObject({ nonceHash: pending.nonceHash });
    expect(await prisma.socialConnectionTransfer.count({ where: { fromUserId: holderId } })).toBe(0);
  });

  it('lets only one of two concurrent transfers of the same account win', async () => {
    const { holderId, externalAccountId } = await heldAccount();
    const callers = await Promise.all([member(), member()]);
    const inputs = await Promise.all(callers.map(async (callerId) => transferInput(await attempt(callerId), externalAccountId)));

    const results = await Promise.all(inputs.map((input) => store.transferConnection!(input)));

    expect(results.map((result) => result.status).sort()).toEqual(['holder_changed', 'transferred']);
    expect(await prisma.socialConnection.count({ where: { platform: 'TIKTOK', externalAccountId } })).toBe(1);
    expect(await prisma.socialConnectionTransfer.count({ where: { fromUserId: holderId } })).toBe(1);
  });

  it('clears transfer history with account deletion of either member', async () => {
    const { holderId, externalAccountId } = await heldAccount();
    const callerId = await member();
    await store.transferConnection!(await transferInput(await attempt(callerId), externalAccountId));

    await store.deleteAllForUser!(callerId);
    expect(await prisma.socialConnectionTransfer.findFirst({ where: { fromUserId: holderId } }))
      .toMatchObject({ toUserId: null });
    await store.deleteAllForUser!(holderId);
    expect(await prisma.socialConnectionTransfer.count({ where: { fromUserId: holderId } })).toBe(0);
  });
  // Account sets (2026-11-14): one account per platform per set; each social
  // account still belongs to one member only.
  it('keeps one account per platform in each set and replaces within a set', async () => {
    const userId = await member();
    const id = (name: string) => name + '-' + userId;
    await store.upsert({ userId, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: id('a'), externalAccountId: id('ext-a') });
    await store.upsert({ userId, platform: 'TIKTOK', setNumber: 2, postPeerAccountId: id('b'), externalAccountId: id('ext-b') });
    await store.upsert({ userId, platform: 'TIKTOK', setNumber: 2, postPeerAccountId: id('c'), externalAccountId: id('ext-c') });
    const accounts = await store.listConnections({ userId, platform: 'TIKTOK' });
    expect(accounts.map(({ setNumber, postPeerAccountId }) => [setNumber, postPeerAccountId])).toEqual([[1, id('a')], [2, id('c')]]);
    expect(await prisma.socialConnection.count({ where: { userId } })).toBe(2);
  });

  it('adds accounts to two sets concurrently without losing either', async () => {
    const userId = await member();
    const results = await Promise.allSettled([1, 2].map((setNumber) => store.upsert({
      userId, platform: 'TIKTOK', setNumber, postPeerAccountId: `integration-${setNumber}-${userId}`,
      externalAccountId: `external-${setNumber}-${userId}`
    })));
    expect(results.every((result) => result.status === 'fulfilled')).toBe(true);
    expect(await prisma.socialConnection.count({ where: { userId, platform: 'TIKTOK' } })).toBe(2);
  });

  it('still refuses one social account in two sets or for two members', async () => {
    const [first, second] = await Promise.all([member(), member()]);
    const shared = `shared-${randomUUID()}`;
    await store.upsert({ userId: first, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: `integration-${shared}`, externalAccountId: shared });
    await expect(store.upsert({ userId: first, platform: 'TIKTOK', setNumber: 2, postPeerAccountId: `integration-again-${shared}`, externalAccountId: shared }))
      .rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
    await expect(store.upsert({ userId: second, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: `integration-other-${shared}`, externalAccountId: shared }))
      .rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
  });

  it('stores set names and the active choice, and deletes them with the account', async () => {
    const userId = await member();
    await store.renameAccountSet!({ userId, setNumber: 2, name: 'ร้าน B' });
    await store.setActiveAccountSets!({ userId, setNumbers: [2], now: new Date().toISOString() });
    await store.setActiveAccountSets!({ userId, setNumbers: [3], now: new Date().toISOString() });
    const sets = await store.listAccountSets(userId);
    expect(sets).toEqual([
      { setNumber: 2, name: 'ร้าน B' },
      { setNumber: 3, activeSelectedAt: expect.any(String) }
    ]);
    await store.deleteAllForUser!(userId);
    expect(await prisma.socialAccountSet.count({ where: { userId } })).toBe(0);
  });

  it('moves only the transferred account into the chosen set of the caller', async () => {
    const holderId = await member();
    const kept = `kept-${randomUUID()}`;
    const moved = `moved-${randomUUID()}`;
    await store.upsert({ userId: holderId, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: `integration-${kept}`, externalAccountId: kept });
    const holderMoved = await store.upsert({ userId: holderId, platform: 'TIKTOK', setNumber: 2, postPeerAccountId: `integration-${moved}`, externalAccountId: moved });
    const callerId = await member();
    const pending = await attempt(callerId);
    await prisma.socialConnectAttempt.update({ where: { nonceHash: pending.nonceHash }, data: { setNumber: 2 } });
    const result = await store.transferConnection!({
      ...completion(pending, moved),
      setNumber: 2,
      integration: { postPeerAccountId: `integration-again-${moved}`, externalAccountId: moved },
      expectedHolder: { userId: holderId, connectionId: holderMoved.id!, postPeerAccountId: holderMoved.postPeerAccountId, externalAccountId: moved }
    });
    expect(result.status).toBe('transferred');
    expect((await store.listConnections({ userId: holderId })).map(({ externalAccountId }) => externalAccountId)).toEqual([kept]);
    expect((await store.listConnections({ userId: callerId })).map(({ setNumber, externalAccountId }) => [setNumber, externalAccountId]))
      .toEqual([[2, moved]]);
  });

  it('keeps the first PostProxy group of a set when two saves race and clears groups with the account', async () => {
    const userId = await member();
    const groups = [`grp-a-${randomUUID()}`, `grp-b-${randomUUID()}`];
    const results = await Promise.all(groups.map((groupId) => store.savePostProxyGroup!({ userId, setNumber: 1, groupId })));
    expect(new Set(results.map(({ groupId }) => groupId)).size).toBe(1);
    expect(await prisma.postProxyProfileGroup.count({ where: { userId } })).toBe(1);
    expect(await store.deletePostProxyGroup!({ userId, setNumber: 1, groupId: 'not-the-stored-one' })).toBe(false);
    await store.savePostProxyGroup!({ userId, setNumber: 2, groupId: `grp-c-${randomUUID()}` });
    await store.deleteAllForUser!(userId);
    expect(await prisma.postProxyProfileGroup.count({ where: { userId } })).toBe(0);
  });

  it('stores PostProxy attempt fields, records a return only while live, and resets them for a PostPeer attempt', async () => {
    const userId = await member();
    const nonceHash = createHash('sha256').update(randomUUID()).digest('hex');
    const returnTokenHash = createHash('sha256').update(randomUUID()).digest('hex');
    await store.beginConnectAttempt({
      userId, platform: 'FACEBOOK_REELS', setNumber: 2, profileId: `grp-${randomUUID()}`, nonceHash,
      expiresAt: new Date(Date.now() + 60_000).toISOString(), baselineIntegrationIds: [], provider: 'POSTPROXY',
      returnTokenHash, returnTarget: 'android'
    });
    const result = { status: 'connected' as const, profileId: 'prof_db', platformId: 'fb-db' };
    expect(await store.recordConnectAttemptReturn!({ returnTokenHash, result, now: new Date().toISOString() }))
      .toMatchObject({ provider: 'POSTPROXY', returnTarget: 'android', providerResult: result });
    expect(await store.recordConnectAttemptReturn!({
      returnTokenHash, result, now: new Date(Date.now() + 120_000).toISOString()
    })).toBeUndefined();
    await store.beginConnectAttempt({
      userId, platform: 'FACEBOOK_REELS', profileId: 'postpeer-profile', nonceHash: `${nonceHash}-pp`,
      expiresAt: new Date(Date.now() + 60_000).toISOString(), baselineIntegrationIds: ['seen']
    });
    const row = await prisma.socialConnectAttempt.findUnique({ where: { nonceHash: `${nonceHash}-pp` } });
    expect(row).toMatchObject({ provider: 'POSTPEER', returnTokenHash: null, returnTarget: null, providerResult: null });
  });

  it('round-trips a PostProxy Facebook Page connection and keeps one Page per member', async () => {
    const [first, second] = await Promise.all([member(), member()]);
    const pageId = `page-${randomUUID()}`;
    const saved = await store.upsert({
      userId: first, platform: 'FACEBOOK_REELS', provider: 'POSTPROXY', postPeerAccountId: `prof-${randomUUID()}`,
      externalAccountId: pageId, providerPlacementId: pageId, displayName: 'Shop Page'
    });
    expect(saved).toMatchObject({ provider: 'POSTPROXY', providerPlacementId: pageId, externalAccountId: pageId });
    await expect(store.upsert({
      userId: second, platform: 'FACEBOOK_REELS', provider: 'POSTPROXY', postPeerAccountId: `prof-${randomUUID()}`,
      externalAccountId: pageId, providerPlacementId: pageId
    })).rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
    // A PostPeer write into the same slot resets the provider columns.
    const replaced = await store.upsert({ userId: first, platform: 'FACEBOOK_REELS', postPeerAccountId: `integration-${randomUUID()}` });
    expect(replaced).not.toHaveProperty('provider');
    expect(await prisma.socialConnection.findFirst({ where: { userId: first } }))
      .toMatchObject({ provider: 'POSTPEER', providerPlacementId: null });
  });

  it('saves a direct TikTok connection with its credential in one transaction and drops it with the slot', async () => {
    const userId = await member();
    const credentials = createPrismaTikTokCredentialStore({
      prisma: prisma as unknown as { tikTokCredential: PrismaTikTokCredentialDelegate }
    });
    const openId = `open-${randomUUID()}`;
    const nonceHash = createHash('sha256').update(randomUUID()).digest('hex');
    await store.beginConnectAttempt({
      userId, platform: 'TIKTOK', profileId: 'tiktok-direct', nonceHash, provider: 'TIKTOK',
      returnTokenHash: createHash('sha256').update(randomUUID()).digest('hex'),
      expiresAt: new Date(Date.now() + 60_000).toISOString(), baselineIntegrationIds: []
    });
    const sealed = {
      openId, keyVersion: 1, scopes: ['user.info.basic', 'video.publish', 'video.upload'],
      accessTokenSealed: 'sealed-access-1', accessExpiresAt: new Date(Date.now() + 7_200_000).toISOString(),
      refreshTokenSealed: 'sealed-refresh-1', refreshExpiresAt: new Date(Date.now() + 86_400_000).toISOString()
    };
    const saved = await store.completeConnectAttempt({
      userId, platform: 'TIKTOK', profileId: 'tiktok-direct', nonceHash, now: new Date().toISOString(),
      integration: { provider: 'TIKTOK', postPeerAccountId: `tiktok:${openId}`, externalAccountId: openId, displayName: 'Mina' },
      tikTokCredential: sealed
    });
    expect(saved).toMatchObject({ provider: 'TIKTOK', externalAccountId: openId });
    await expect(credentials.getByConnection(saved!.id!)).resolves.toMatchObject({ userId, openId, refreshTokenSealed: 'sealed-refresh-1' });
    await expect(credentials.listRefreshDue({ before: new Date(Date.now() + 2 * 86_400_000).toISOString(), limit: 500 }))
      .resolves.toEqual(expect.arrayContaining([expect.objectContaining({ connectionId: saved!.id })]));

    // Compare-and-swap on the sealed refresh token.
    const tokens = { ...sealed, accessTokenSealed: 'sealed-access-2', refreshTokenSealed: 'sealed-refresh-2' };
    await expect(credentials.updateTokens({ connectionId: saved!.id!, expectedRefreshTokenSealed: 'stale', tokens })).resolves.toBe(false);
    await expect(credentials.updateTokens({ connectionId: saved!.id!, expectedRefreshTokenSealed: 'sealed-refresh-1', tokens })).resolves.toBe(true);

    // The same account rewritten keeps the tokens; another provider drops them.
    await store.upsert({ userId, platform: 'TIKTOK', provider: 'TIKTOK', postPeerAccountId: `tiktok:${openId}`, externalAccountId: openId });
    await expect(credentials.getByConnection(saved!.id!)).resolves.toBeDefined();
    await store.upsert({ userId, platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: `prof-${randomUUID()}`, externalAccountId: `tt-${randomUUID()}` });
    await expect(credentials.getByConnection(saved!.id!)).resolves.toBeUndefined();
  });

  it('rolls the credential back with an already-linked TikTok account', async () => {
    const [first, second] = await Promise.all([member(), member()]);
    const openId = `open-${randomUUID()}`;
    const connect = async (userId: string) => {
      const nonceHash = createHash('sha256').update(randomUUID()).digest('hex');
      await store.beginConnectAttempt({
        userId, platform: 'TIKTOK', profileId: 'tiktok-direct', nonceHash, provider: 'TIKTOK',
        expiresAt: new Date(Date.now() + 60_000).toISOString(), baselineIntegrationIds: []
      });
      return store.completeConnectAttempt({
        userId, platform: 'TIKTOK', profileId: 'tiktok-direct', nonceHash, now: new Date().toISOString(),
        integration: { provider: 'TIKTOK', postPeerAccountId: `tiktok:${openId}`, externalAccountId: openId },
        tikTokCredential: {
          openId, keyVersion: 1, scopes: [], accessTokenSealed: `a-${userId}`, accessExpiresAt: new Date().toISOString(),
          refreshTokenSealed: `r-${userId}`, refreshExpiresAt: new Date(Date.now() + 86_400_000).toISOString()
        }
      });
    };
    await connect(first);
    await expect(connect(second)).rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
    expect(await prisma.tikTokCredential.count({ where: { userId: second } })).toBe(0);
    expect(await prisma.tikTokCredential.count({ where: { userId: first } })).toBe(1);
  });

  // PostProxy profile webhooks (2026-12-15): of two concurrent deliveries
  // only one marks the account (and so pushes); a reconnect clears it; a
  // refresh rename keeps it; an owner being deleted is never written.
  it('marks a provider-side disconnect once under concurrency and clears it on a reconnect', async () => {
    const [userId, other] = await Promise.all([member(), member()]);
    const profileId = `prof-${randomUUID()}`;
    const externalAccountId = `ig-${randomUUID()}`;
    const saved = await store.upsert({
      userId, platform: 'INSTAGRAM_REELS', setNumber: 2, provider: 'POSTPROXY', postPeerAccountId: profileId,
      externalAccountId, displayName: 'Shop'
    });
    await store.upsert({ userId: other, platform: 'TIKTOK', postPeerAccountId: `integration-${randomUUID()}` });
    await expect(store.findPostProxyConnectionByProfileId!(profileId)).resolves.toMatchObject({ id: saved.id, userId, setNumber: 2 });
    const mark = (disconnectedAt: string | null, overrides: Record<string, string> = {}) => ({
      userId, connectionId: saved.id!, postPeerAccountId: profileId, disconnectedAt, ...overrides
    });

    const claims = await Promise.all([1, 2, 3].map((minute) =>
      store.setProviderDisconnected!(mark(`2026-12-15T09:0${minute}:00.000Z`))));
    expect(claims.filter(Boolean)).toHaveLength(1);
    const marked = await store.findPostProxyConnectionByProfileId!(profileId);
    expect(marked?.providerDisconnectedAt).toMatch(/^2026-12-15T09:0[123]:00\.000Z$/);
    await expect(store.setProviderDisconnected!(mark('2026-12-15T09:09:00.000Z', { userId: other }))).resolves.toBe(false);

    // A refresh that only renames the same profile keeps the mark.
    await store.reconcileExistingConnection({
      userId, platform: 'INSTAGRAM_REELS', expectedPostPeerAccountId: profileId, expectedExternalAccountId: externalAccountId,
      integration: { provider: 'POSTPROXY', postPeerAccountId: profileId, externalAccountId, displayName: 'Shop 2' }
    });
    await expect(store.findPostProxyConnectionByProfileId!(profileId))
      .resolves.toMatchObject({ displayName: 'Shop 2', providerDisconnectedAt: marked?.providerDisconnectedAt });

    // A reconnect keeps the profile id and saves into the slot: cleared.
    await store.upsert({
      userId, platform: 'INSTAGRAM_REELS', setNumber: 2, provider: 'POSTPROXY', postPeerAccountId: profileId, externalAccountId
    });
    await expect(store.findPostProxyConnectionByProfileId!(profileId)).resolves.not.toHaveProperty('providerDisconnectedAt');
    await expect(store.setProviderDisconnected!(mark(null))).resolves.toBe(false);
    await expect(store.setProviderDisconnected!(mark('2026-12-15T10:00:00.000Z'))).resolves.toBe(true);
    await expect(store.setProviderDisconnected!(mark(null))).resolves.toBe(true);
    expect((await prisma.socialConnection.findUnique({ where: { id: saved.id! } }))?.providerDisconnectedAt).toBeNull();

    await prisma.managedUploadOwner.update({ where: { ownerId: userId }, data: { status: 'DELETING' } });
    await expect(store.setProviderDisconnected!(mark('2026-12-15T11:00:00.000Z')))
      .rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
    expect((await prisma.socialConnection.findUnique({ where: { id: saved.id! } }))?.providerDisconnectedAt).toBeNull();
  });

  // A refresh without the nonce (2026-12-10) reads these and completes by
  // the stored hash.
  it('lists only the member\'s unexpired attempts, and their stored hash completes one once', async () => {
    const [userId, other] = await Promise.all([member(), member()]);
    const live = await attempt(userId);
    await store.beginConnectAttempt({
      userId, platform: 'YOUTUBE_SHORTS', setNumber: 2, profileId: 'grp-lost', provider: 'POSTPROXY',
      nonceHash: createHash('sha256').update(randomUUID()).digest('hex'), returnTokenHash: `return-${randomUUID()}`,
      expiresAt: new Date(Date.now() - 1_000).toISOString(), baselineIntegrationIds: []
    });
    await attempt(other);
    const listed = await store.listLiveConnectAttempts!({ userId, now: new Date().toISOString() });
    // Like getConnectAttempt, the row's own timestamps ride along unused.
    expect(listed).toEqual([expect.objectContaining({ ...live, setNumber: 1 })]);
    expect(listed[0]).not.toHaveProperty('provider');
    const input = { ...completion(live), nonceHash: listed[0]!.nonceHash };
    const results = await Promise.all([store.completeConnectAttempt(input), store.completeConnectAttempt(input)]);
    expect(results.filter(Boolean)).toHaveLength(1);
    await expect(store.listLiveConnectAttempts!({ userId, now: new Date().toISOString() })).resolves.toEqual([]);
    expect(await store.listLiveConnectAttempts!({ userId: other, now: new Date().toISOString() })).toHaveLength(1);
  });
});
