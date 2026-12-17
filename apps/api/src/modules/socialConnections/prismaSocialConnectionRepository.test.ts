import { Prisma } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';

import {
  createPrismaSocialConnectionRepository,
  type PrismaSocialConnectionClient,
  type PrismaSocialConnectionTransaction
} from './prismaSocialConnectionRepository.js';
import {
  PostPeerProfileOwnershipConflictError,
  type CompleteSocialConnectAttemptInput,
  automaticSocialConnectionPlatforms,
  supportedSocialConnectionPlatforms
} from './socialConnectionStore.js';

const attemptRow = {
  userId: 'owner-a', platform: 'TIKTOK', profileId: 'profile-a', nonceHash: 'hash-a',
  expiresAt: new Date('2026-10-23T10:15:00.000Z'), baselineIntegrationIds: ['integration-old']
};
const completion: CompleteSocialConnectAttemptInput = {
  userId: 'owner-a', platform: 'TIKTOK', profileId: 'profile-a', nonceHash: 'hash-a',
  integration: { postPeerAccountId: 'integration-new', externalAccountId: 'external-new' },
  now: '2026-10-23T10:01:00.000Z'
};

const createPrisma = (
  delegate: Partial<PrismaSocialConnectionClient['socialConnection']>,
  profileDelegate: Partial<PrismaSocialConnectionClient['postPeerProfile']> = {},
  attemptDelegate: Partial<PrismaSocialConnectionClient['socialConnectAttempt']> = {}
): PrismaSocialConnectionClient => {
  const transaction: PrismaSocialConnectionTransaction = {
  socialConnection: {
    findMany: vi
      .fn<PrismaSocialConnectionClient['socialConnection']['findMany']>()
      .mockResolvedValue([]),
    findUnique: vi
      .fn<PrismaSocialConnectionClient['socialConnection']['findUnique']>()
      .mockResolvedValue(null),
    upsert: vi.fn<PrismaSocialConnectionClient['socialConnection']['upsert']>(),
    deleteMany: vi
      .fn<PrismaSocialConnectionClient['socialConnection']['deleteMany']>()
      .mockResolvedValue({ count: 0 }),
    ...delegate
  },
  postPeerProfile: {
    findUnique: vi
      .fn<PrismaSocialConnectionClient['postPeerProfile']['findUnique']>()
      .mockResolvedValue(null),
    create: vi
      .fn<PrismaSocialConnectionClient['postPeerProfile']['create']>()
      .mockResolvedValue({ profileId: 'profile-1' }),
    deleteMany: vi
      .fn<PrismaSocialConnectionClient['postPeerProfile']['deleteMany']>()
      .mockResolvedValue({ count: 0 }),
    ...profileDelegate
  },
  managedUploadOwner: {
    upsert: vi.fn().mockResolvedValue({ status: 'ACTIVE' }),
    updateMany: vi.fn().mockResolvedValue({ count: 1 })
  },
  socialConnectAttempt: {
    findUnique: vi.fn().mockResolvedValue(null),
    upsert: vi.fn(),
    deleteMany: vi.fn().mockResolvedValue({ count: 0 }),
    ...attemptDelegate
  }
  };
  return { ...transaction, $transaction: vi.fn(async (operation) => operation(transaction)) };
};

describe('createPrismaSocialConnectionRepository', () => {
  it('reads a coherent disconnect snapshot under the owner lock without consuming its nonce or deleting its link', async () => {
    const order: string[] = [];
    const prisma = createPrisma({ findMany: vi.fn(async () => {
      order.push('read-connection');
      return [{ id: 'connection-a', userId: 'owner-a', platform: 'TIKTOK', postPeerAccountId: 'integration-old', externalAccountId: 'external-old', displayName: null, connectedAt: new Date(completion.now), updatedAt: new Date(completion.now) }];
    }) }, {}, { findUnique: vi.fn(async () => { order.push('read-attempt'); return attemptRow; }) });
    prisma.managedUploadOwner.updateMany = vi.fn(async () => { order.push('owner-lock'); return { count: 1 }; });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.getDisconnectSnapshot({ userId: 'owner-a', platform: 'TIKTOK' })).resolves.toMatchObject({ connection: { postPeerAccountId: 'integration-old' }, nonceHash: 'hash-a' });
    expect(order).toEqual(['owner-lock', 'read-connection', 'read-attempt']);
    expect(prisma.socialConnectAttempt.findUnique).toHaveBeenCalledWith({ where: { userId_platform: { userId: 'owner-a', platform: 'TIKTOK' } } });
    expect(prisma.socialConnectAttempt.deleteMany).not.toHaveBeenCalled();
    expect(prisma.socialConnection.deleteMany).not.toHaveBeenCalled();
    expect(prisma.socialConnection.upsert).not.toHaveBeenCalled();
  });

  it('snapshots a pending attempt even when no local connection exists', async () => {
    const prisma = createPrisma({}, {}, { findUnique: vi.fn().mockResolvedValue(attemptRow) });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.getDisconnectSnapshot({ userId: 'owner-a', platform: 'TIKTOK' })).resolves.toEqual({ nonceHash: 'hash-a' });
    expect(prisma.socialConnectAttempt.deleteMany).not.toHaveBeenCalled();
  });
  it.each([false, true])('does not overwrite or remove a newer stored binding using stale maintenance (missing integration: %s)', async (missing) => {
    const prisma = createPrisma({ findUnique: vi.fn().mockResolvedValue({
      id: 'connection-a', userId: 'owner-a', platform: 'TIKTOK', postPeerAccountId: 'integration-new', externalAccountId: 'external-new', displayName: null,
      connectedAt: new Date(completion.now), updatedAt: new Date(completion.now)
    }) });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.reconcileExistingConnection({ userId: 'owner-a', platform: 'TIKTOK', expectedPostPeerAccountId: 'integration-old', expectedExternalAccountId: 'external-old',
      ...(missing ? {} : { integration: { postPeerAccountId: 'integration-old', externalAccountId: 'external-old' } })
    })).resolves.toBeUndefined();
    expect(prisma.socialConnection.upsert).not.toHaveBeenCalled();
    expect(prisma.socialConnection.deleteMany).not.toHaveBeenCalled();
    expect(prisma.socialConnectAttempt.deleteMany).not.toHaveBeenCalled();
  });

  it('retires the expected missing connection in an owner transaction without deleting attempts', async () => {
    const prisma = createPrisma({ findUnique: vi.fn().mockResolvedValue({
      id: 'connection-a', userId: 'owner-a', platform: 'TIKTOK', postPeerAccountId: 'integration-old', externalAccountId: 'external-old', displayName: null,
      connectedAt: new Date(completion.now), updatedAt: new Date(completion.now)
    }) });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await repository.reconcileExistingConnection({ userId: 'owner-a', platform: 'TIKTOK', expectedPostPeerAccountId: 'integration-old', expectedExternalAccountId: 'external-old' });
    // Only the expected account is retired; the member's other sets stay.
    expect(prisma.socialConnection.deleteMany).toHaveBeenCalledWith({ where: {
      userId: 'owner-a', platform: 'TIKTOK', postPeerAccountId: 'integration-old'
    } });
    expect(prisma.socialConnectAttempt.deleteMany).not.toHaveBeenCalled();
    expect(prisma.$transaction).toHaveBeenCalled();
  });
  it('consumes a matching nonce and writes the connection in the same owner-fenced transaction', async () => {
    const order: string[] = [];
    const prisma = createPrisma({ upsert: vi.fn(async () => {
      order.push('upsert');
      return { id: 'connection-a', userId: 'owner-a', platform: 'TIKTOK', postPeerAccountId: 'integration-new', externalAccountId: 'external-new', displayName: null, connectedAt: new Date(completion.now), updatedAt: new Date(completion.now) };
    }) }, {}, {
      findUnique: vi.fn().mockResolvedValue(attemptRow),
      deleteMany: vi.fn(async () => { order.push('consume'); return { count: 1 }; })
    });
    prisma.managedUploadOwner.updateMany = vi.fn(async () => { order.push('owner-lock'); return { count: 1 }; });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    expect((await repository.completeConnectAttempt(completion))?.postPeerAccountId).toBe('integration-new');
    expect(order).toEqual(['owner-lock', 'consume', 'upsert']);
    expect(prisma.socialConnectAttempt.deleteMany).toHaveBeenCalledWith({ where: {
      userId: 'owner-a', platform: 'TIKTOK', profileId: 'profile-a', nonceHash: 'hash-a', expiresAt: { gt: new Date(completion.now) }
    } });
    expect(prisma.$transaction).toHaveBeenCalledWith(expect.any(Function), { isolationLevel: 'Serializable', maxWait: 5000, timeout: 10000 });
  });

  it.each([
    ['wrong owner', { userId: 'owner-b' }],
    ['wrong platform', { platform: 'YOUTUBE_SHORTS' }],
    ['wrong profile', { profileId: 'profile-b' }],
    ['wrong nonce', { nonceHash: 'hash-b' }],
    ['expired', { now: '2026-10-23T10:15:00.000Z' }],
    ['pre-existing integration', { integration: { postPeerAccountId: 'integration-old' } }]
  ] as const)('does not consume or write for %s completion', async (_label, override) => {
    const prisma = createPrisma({}, {}, { findUnique: vi.fn().mockResolvedValue(attemptRow) });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.completeConnectAttempt({ ...completion, ...override })).resolves.toBeUndefined();
    expect(prisma.socialConnectAttempt.deleteMany).not.toHaveBeenCalled();
    expect(prisma.socialConnection.upsert).not.toHaveBeenCalled();
  });

  it('does not write if another refresh already consumed the conditional nonce', async () => {
    const prisma = createPrisma({}, {}, { findUnique: vi.fn().mockResolvedValue(attemptRow), deleteMany: vi.fn().mockResolvedValue({ count: 0 }) });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.completeConnectAttempt(completion)).resolves.toBeUndefined();
    expect(prisma.socialConnection.upsert).not.toHaveBeenCalled();
  });

  it('throws a completion collision out of the transaction so its nonce deletion rolls back', async () => {
    const prisma = createPrisma({ upsert: vi.fn().mockRejectedValue(Object.assign(new Error('unique'), { code: 'P2002' })) }, {}, {
      findUnique: vi.fn().mockResolvedValue(attemptRow), deleteMany: vi.fn().mockResolvedValue({ count: 1 })
    });
    const rejectedTransaction = vi.fn();
    const execute = prisma.$transaction;
    prisma.$transaction = async (operation, options) => {
      try { return await execute(operation, options); }
      catch (error) { rejectedTransaction(error); throw error; }
    };
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.completeConnectAttempt(completion)).rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
    expect(rejectedTransaction).toHaveBeenCalledWith(expect.objectContaining({ code: 'P2002' }));
  });

  it('replaces the one user-platform attempt and stores only a hash and a baseline snapshot', async () => {
    const prisma = createPrisma({});
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await repository.beginConnectAttempt({ ...attemptRow, platform: 'TIKTOK', expiresAt: attemptRow.expiresAt.toISOString() });
    // Every provider field is written, so a PostPeer attempt never keeps an
    // older PostProxy return token or result.
    const providerDefaults = { provider: 'POSTPEER', returnTokenHash: null, returnTarget: null, providerResult: Prisma.DbNull };
    expect(prisma.socialConnectAttempt.upsert).toHaveBeenCalledWith({
      where: { userId_platform: { userId: 'owner-a', platform: 'TIKTOK' } },
      create: { ...attemptRow, setNumber: 1, ...providerDefaults },
      update: { profileId: 'profile-a', nonceHash: 'hash-a', setNumber: 1, expiresAt: attemptRow.expiresAt, baselineIntegrationIds: ['integration-old'], ...providerDefaults }
    });
  });

  it('does not expose another owner attempt and scopes stale cleanup to its nonce', async () => {
    const prisma = createPrisma({}, {}, { findUnique: vi.fn().mockResolvedValue(attemptRow) });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.getConnectAttempt({ userId: 'owner-b', nonceHash: 'hash-a' })).resolves.toBeUndefined();
    await repository.cancelConnectAttempt({ userId: 'owner-a', platform: 'TIKTOK', nonceHash: 'stale-hash' });
    expect(prisma.socialConnectAttempt.deleteMany).toHaveBeenCalledWith({ where: { userId: 'owner-a', platform: 'TIKTOK', nonceHash: 'stale-hash' } });
  });

  it.each(['DELETING', 'DELETED'] as const)('never writes an attempt or connection after the owner becomes %s', async (status) => {
    const prisma = createPrisma({});
    prisma.managedUploadOwner.upsert = vi.fn().mockResolvedValue({ status });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.beginConnectAttempt({ ...attemptRow, platform: 'TIKTOK', expiresAt: attemptRow.expiresAt.toISOString() })).rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
    await expect(repository.completeConnectAttempt(completion)).rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
    await expect(repository.upsert({ userId: 'owner-a', platform: 'TIKTOK', postPeerAccountId: 'integration-a' })).rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
    expect(prisma.socialConnectAttempt.upsert).not.toHaveBeenCalled();
    expect(prisma.socialConnectAttempt.deleteMany).not.toHaveBeenCalled();
    expect(prisma.socialConnection.upsert).not.toHaveBeenCalled();
  });

  it('disconnect and account deletion remove pending attempts', async () => {
    const prisma = createPrisma({});
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await repository.disconnect({ userId: 'owner-a', platform: 'TIKTOK' });
    expect(prisma.socialConnectAttempt.deleteMany).toHaveBeenLastCalledWith({ where: { userId: 'owner-a', platform: 'TIKTOK' } });
    await repository.deleteAllForUser?.('owner-a');
    expect(prisma.socialConnectAttempt.deleteMany).toHaveBeenLastCalledWith({ where: { userId: 'owner-a' } });
  });
  it.each(['platform_externalAccountId', 'postPeerAccountId'])('maps %s account uniqueness conflicts to a safe ownership error', async (target) => {
    const prisma = createPrisma({ upsert: vi.fn().mockRejectedValue(Object.assign(new Error('Unique constraint failed'), { code: 'P2002', meta: { target } })) });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.upsert({ userId: 'owner-b', platform: 'TIKTOK', postPeerAccountId: 'integration-owned', externalAccountId: 'external-owned' }))
      .rejects.toMatchObject({ name: 'SocialAccountAlreadyLinkedError' });
  });
  it.each(['YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'] as const)('returns an opaque changing %s account revision', async (platform) => {
    const record = { id: 'local-connection', userId: 'owner', platform, postPeerAccountId: 'provider-secret-old', displayName: null, externalAccountId: null, connectedAt: new Date('2026-10-15T10:00:00.000Z'), updatedAt: new Date('2026-10-15T10:00:00.000Z') };
    const findMany = vi.fn<PrismaSocialConnectionClient['socialConnection']['findMany']>().mockResolvedValue([record]);
    const repository = createPrismaSocialConnectionRepository({ prisma: createPrisma({ findMany }) });
    const first = (await repository.listForUser('owner')).find((entry) => entry.platform === platform)!;
    expect(first.connectionRevision).toMatch(/^[a-f0-9]{64}$/);
    findMany.mockResolvedValue([{ ...record, postPeerAccountId: 'provider-secret-new' }]);
    const next = (await repository.listForUser('owner')).find((entry) => entry.platform === platform)!;
    expect(next.connectionId).toBe(first.connectionId);
    expect(next.connectionRevision).not.toBe(first.connectionRevision);
    expect(JSON.stringify(next)).not.toContain('provider-secret');
  });
  it('lists connected social accounts with disconnected defaults', async () => {
    const connectedAt = new Date('2026-06-26T02:00:00.000Z');
    const updatedAt = new Date('2026-06-26T03:00:00.000Z');
    const prisma = createPrisma({
      findMany: vi
        .fn<PrismaSocialConnectionClient['socialConnection']['findMany']>()
        .mockResolvedValue([
          {
            id: 'local-connection-1',
            userId: 'seller-1',
            platform: 'TIKTOK',
            postPeerAccountId: 'postpeer-tiktok-1',
            displayName: 'Seller TikTok',
            externalAccountId: '@seller-1',
            connectedAt,
            updatedAt
          }
        ])
    });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.listForUser('seller-1')).resolves.toEqual([
      {
        platform: 'TIKTOK',
        connected: true,
        connectionId: 'local-connection-1',
        connectionRevision: expect.stringMatching(/^[a-f0-9]{64}$/),
        displayName: 'Seller TikTok',
        externalAccountId: '@seller-1',
        connectedAt: '2026-06-26T02:00:00.000Z'
      },
      {
        platform: 'YOUTUBE_SHORTS',
        connected: false
      },
      {
        platform: 'INSTAGRAM_REELS',
        connected: false
      },
      {
        platform: 'FACEBOOK_REELS',
        connected: false
      },
      {
        platform: 'THREADS',
        connected: false
      }
    ]);
    expect(prisma.socialConnection.findMany).toHaveBeenCalledWith({
      where: {
        userId: 'seller-1',
        platform: {
          in: supportedSocialConnectionPlatforms
        }
      },
      select: {
        id: true,
        userId: true,
        platform: true,
        setNumber: true,
        provider: true,
        postPeerAccountId: true,
        displayName: true,
        externalAccountId: true,
        providerPlacementId: true,
        providerDisconnectedAt: true,
        accountKind: true,
        connectedAt: true,
        updatedAt: true
      }
    });
  });

  it('does not map unsupported Prisma platform rows into domain connections', async () => {
    const connectedAt = new Date('2026-06-26T02:00:00.000Z');
    const updatedAt = new Date('2026-06-26T03:00:00.000Z');
    const prisma = createPrisma({
      findMany: vi
        .fn<PrismaSocialConnectionClient['socialConnection']['findMany']>()
        .mockResolvedValue([
          {
            userId: 'seller-1',
            platform: 'SHOPEE_VIDEO',
            postPeerAccountId: 'postpeer-shopee-1',
            displayName: 'Seller Shopee',
            externalAccountId: 'seller-shopee',
            connectedAt,
            updatedAt
          }
        ])
    });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.listForUser('seller-1')).resolves.toEqual(
      automaticSocialConnectionPlatforms.map((platform) => ({
        platform,
        connected: false
      }))
    );
  });

  it('upserts a social connection by user and platform', async () => {
    const connectedAt = new Date('2026-06-26T02:00:00.000Z');
    const updatedAt = new Date('2026-06-26T03:00:00.000Z');
    const prisma = createPrisma({
      upsert: vi
        .fn<PrismaSocialConnectionClient['socialConnection']['upsert']>()
        .mockResolvedValue({
          userId: 'seller-1',
          platform: 'TIKTOK',
          postPeerAccountId: 'postpeer-tiktok-1',
          displayName: 'Seller TikTok',
          externalAccountId: '@seller-1',
          connectedAt,
          updatedAt
        })
    });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(
      repository.upsert({
        userId: 'seller-1',
        platform: 'TIKTOK',
        postPeerAccountId: 'postpeer-tiktok-1',
        displayName: 'Seller TikTok',
        externalAccountId: '@seller-1'
      })
    ).resolves.toEqual({
      userId: 'seller-1',
      platform: 'TIKTOK',
      setNumber: 1,
      postPeerAccountId: 'postpeer-tiktok-1',
      displayName: 'Seller TikTok',
      externalAccountId: '@seller-1',
      connectedAt: '2026-06-26T02:00:00.000Z',
      updatedAt: '2026-06-26T03:00:00.000Z'
    });
    expect(prisma.socialConnection.upsert).toHaveBeenCalledWith({
      where: {
        userId_platform_setNumber: {
          userId: 'seller-1',
          platform: 'TIKTOK',
          setNumber: 1
        }
      },
      update: {
        provider: 'POSTPEER',
        postPeerAccountId: 'postpeer-tiktok-1',
        displayName: 'Seller TikTok',
        externalAccountId: '@seller-1',
        providerPlacementId: null,
        providerDisconnectedAt: null,
        // Only reminder channels keep a kind; any other save clears it.
        accountKind: null
      },
      create: {
        userId: 'seller-1',
        platform: 'TIKTOK',
        setNumber: 1,
        provider: 'POSTPEER',
        postPeerAccountId: 'postpeer-tiktok-1',
        displayName: 'Seller TikTok',
        externalAccountId: '@seller-1',
        providerPlacementId: null,
        providerDisconnectedAt: null,
        // Only reminder channels keep a kind; any other save clears it.
        accountKind: null
      },
      select: {
        id: true,
        userId: true,
        platform: true,
        setNumber: true,
        provider: true,
        postPeerAccountId: true,
        displayName: true,
        externalAccountId: true,
        providerPlacementId: true,
        providerDisconnectedAt: true,
        accountKind: true,
        connectedAt: true,
        updatedAt: true
      }
    });
  });

  it('normalizes empty optional metadata to null before upserting', async () => {
    const connectedAt = new Date('2026-06-26T02:00:00.000Z');
    const updatedAt = new Date('2026-06-26T03:00:00.000Z');
    const prisma = createPrisma({
      upsert: vi
        .fn<PrismaSocialConnectionClient['socialConnection']['upsert']>()
        .mockResolvedValue({
          userId: 'seller-1',
          platform: 'TIKTOK',
          postPeerAccountId: 'postpeer-tiktok-1',
          displayName: null,
          externalAccountId: null,
          connectedAt,
          updatedAt
        })
    });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(
      repository.upsert({
        userId: 'seller-1',
        platform: 'TIKTOK',
        postPeerAccountId: 'postpeer-tiktok-1',
        displayName: '',
        externalAccountId: '   '
      })
    ).resolves.toEqual({
      userId: 'seller-1',
      platform: 'TIKTOK',
      setNumber: 1,
      postPeerAccountId: 'postpeer-tiktok-1',
      connectedAt: '2026-06-26T02:00:00.000Z',
      updatedAt: '2026-06-26T03:00:00.000Z'
    });
    expect(prisma.socialConnection.upsert).toHaveBeenCalledWith({
      where: {
        userId_platform_setNumber: {
          userId: 'seller-1',
          platform: 'TIKTOK',
          setNumber: 1
        }
      },
      update: {
        provider: 'POSTPEER',
        postPeerAccountId: 'postpeer-tiktok-1',
        displayName: null,
        externalAccountId: null,
        providerPlacementId: null,
        providerDisconnectedAt: null,
        // Only reminder channels keep a kind; any other save clears it.
        accountKind: null
      },
      create: {
        userId: 'seller-1',
        platform: 'TIKTOK',
        setNumber: 1,
        provider: 'POSTPEER',
        postPeerAccountId: 'postpeer-tiktok-1',
        displayName: null,
        externalAccountId: null,
        providerPlacementId: null,
        providerDisconnectedAt: null,
        // Only reminder channels keep a kind; any other save clears it.
        accountKind: null
      },
      select: {
        id: true,
        userId: true,
        platform: true,
        setNumber: true,
        provider: true,
        postPeerAccountId: true,
        displayName: true,
        externalAccountId: true,
        providerPlacementId: true,
        providerDisconnectedAt: true,
        accountKind: true,
        connectedAt: true,
        updatedAt: true
      }
    });
  });

  it('omits null optional metadata returned from Prisma', async () => {
    const connectedAt = new Date('2026-06-26T02:00:00.000Z');
    const updatedAt = new Date('2026-06-26T03:00:00.000Z');
    const prisma = createPrisma({
      findMany: vi
        .fn<PrismaSocialConnectionClient['socialConnection']['findMany']>()
        .mockResolvedValue([
          {
            userId: 'seller-1',
            platform: 'TIKTOK',
            postPeerAccountId: 'postpeer-tiktok-1',
            displayName: null,
            externalAccountId: null,
            connectedAt,
            updatedAt
          }
        ])
    });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.listForUser('seller-1')).resolves.toEqual([
      {
        platform: 'TIKTOK',
        connected: true,
        connectionRevision: expect.stringMatching(/^[a-f0-9]{64}$/),
        connectedAt: '2026-06-26T02:00:00.000Z'
      },
      {
        platform: 'YOUTUBE_SHORTS',
        connected: false
      },
      {
        platform: 'INSTAGRAM_REELS',
        connected: false
      },
      {
        platform: 'FACEBOOK_REELS',
        connected: false
      },
      {
        platform: 'THREADS',
        connected: false
      }
    ]);
  });

  it('returns whether disconnect removed a connection', async () => {
    const prisma = createPrisma({
      deleteMany: vi
        .fn<PrismaSocialConnectionClient['socialConnection']['deleteMany']>()
        .mockResolvedValue({ count: 1 })
    });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(
      repository.disconnect({
        userId: 'seller-1',
        platform: 'TIKTOK'
      })
    ).resolves.toBe(true);
  });

  it('reads the stored PostPeer profile id for a user', async () => {
    const prisma = createPrisma(
      {},
      {
        findUnique: vi
          .fn<PrismaSocialConnectionClient['postPeerProfile']['findUnique']>()
          .mockResolvedValue({ profileId: 'profile-1' })
      }
    );
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.getProfileId('seller-1')).resolves.toBe('profile-1');
    expect(prisma.postPeerProfile.findUnique).toHaveBeenCalledWith({
      where: { userId: 'seller-1' },
      select: { profileId: true }
    });
  });

  it('claims the PostPeer profile id for a user', async () => {
    const prisma = createPrisma({});
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(
      repository.setProfileId({ userId: 'seller-1', profileId: 'profile-1' })
    ).resolves.toBe('profile-1');

    expect(prisma.postPeerProfile.create).toHaveBeenCalledWith({
      data: { userId: 'seller-1', profileId: 'profile-1' },
      select: { profileId: true }
    });
  });

  it('preserves same-user PostPeer profile assignment idempotence', async () => {
    const prismaError = Object.assign(new Error('Unique constraint failed'), {
      code: 'P2002'
    });
    const create = vi
      .fn<PrismaSocialConnectionClient['postPeerProfile']['create']>()
      .mockResolvedValueOnce({ profileId: 'profile-1' })
      .mockRejectedValueOnce(prismaError);
    const findUnique = vi
      .fn<PrismaSocialConnectionClient['postPeerProfile']['findUnique']>()
      .mockResolvedValue({ profileId: 'profile-1' });
    const prisma = createPrisma({}, { create, findUnique });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(
      repository.setProfileId({ userId: 'seller-1', profileId: 'profile-1' })
    ).resolves.toBe('profile-1');
    await expect(
      repository.setProfileId({ userId: 'seller-1', profileId: 'profile-race-loser' })
    ).resolves.toBe('profile-1');
    expect(create).toHaveBeenCalledTimes(2);
    expect(findUnique).toHaveBeenCalledWith({
      where: { userId: 'seller-1' },
      select: { profileId: true }
    });
  });

  it('maps Prisma profileId unique conflicts to an ownership domain error', async () => {
    const prismaError = Object.assign(new Error('Unique constraint failed'), {
      code: 'P2002',
      meta: { target: ['profileId'] }
    });
    const prisma = createPrisma(
      {},
      {
        create: vi
          .fn<PrismaSocialConnectionClient['postPeerProfile']['create']>()
          .mockRejectedValue(prismaError),
        findUnique: vi
          .fn<PrismaSocialConnectionClient['postPeerProfile']['findUnique']>()
          .mockResolvedValue(null)
      }
    );
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(
      repository.setProfileId({ userId: 'seller-2', profileId: 'profile-owned' })
    ).rejects.toBeInstanceOf(PostPeerProfileOwnershipConflictError);
  });
  describe('account sets', () => {
    const row = (id: string, setNumber: number, platform = 'TIKTOK') => ({
      id, userId: 'owner-a', platform, setNumber, postPeerAccountId: 'integration-' + id, displayName: id,
      externalAccountId: 'external-' + id, connectedAt: new Date('2026-11-14T01:00:00.000Z'), updatedAt: new Date('2026-11-14T01:00:00.000Z')
    });
    // Puts the set delegate on the client and on the transaction it hands out.
    const withSets = (prisma: PrismaSocialConnectionClient, sets: ReturnType<typeof setDelegate>) => {
      prisma.socialAccountSet = sets;
      const run = prisma.$transaction;
      prisma.$transaction = (operation, options) => run((transaction) => operation({ ...transaction, socialAccountSet: sets }), options);
      return sets;
    };
    const setDelegate = (sets: Array<{ setNumber: number; name: string | null; activeSelectedAt: Date | null }> = []) => ({
      findMany: vi.fn().mockResolvedValue(sets),
      upsert: vi.fn().mockResolvedValue({}),
      updateMany: vi.fn().mockResolvedValue({ count: sets.length }),
      deleteMany: vi.fn().mockResolvedValue({ count: sets.length })
    });

    it('saves into the chosen set and replaces only that set\'s account', async () => {
      const upsert = vi.fn().mockResolvedValue(row('second', 2));
      const prisma = createPrisma({ upsert });
      const repository = createPrismaSocialConnectionRepository({ prisma });
      await expect(repository.upsert({ userId: 'owner-a', platform: 'TIKTOK', setNumber: 2, postPeerAccountId: 'integration-second' }))
        .resolves.toMatchObject({ setNumber: 2 });
      expect(upsert).toHaveBeenCalledWith(expect.objectContaining({
        where: { userId_platform_setNumber: { userId: 'owner-a', platform: 'TIKTOK', setNumber: 2 } },
        create: expect.objectContaining({ setNumber: 2 })
      }));
      expect(prisma.socialConnection.deleteMany).not.toHaveBeenCalled();
    });

    it('lists the primary set as the legacy statuses and reads names', async () => {
      const prisma = createPrisma({ findMany: vi.fn().mockResolvedValue([row('first', 1), row('second', 2)]) });
      withSets(prisma, setDelegate([{ setNumber: 2, name: 'Shop B', activeSelectedAt: new Date('2026-11-14T05:00:00.000Z') }]));
      const repository = createPrismaSocialConnectionRepository({ prisma });
      const tiktok = (await repository.listForUser('owner-a')).find((status) => status.platform === 'TIKTOK');
      expect(tiktok).toMatchObject({ connected: true, connectionId: 'second' });
      await expect(repository.getAccountId({ userId: 'owner-a', platform: 'TIKTOK' })).resolves.toBe('integration-second');
      await expect(repository.listAccountSets('owner-a')).resolves.toEqual([
        { setNumber: 2, name: 'Shop B', activeSelectedAt: '2026-11-14T05:00:00.000Z' }
      ]);
    });

    it('stores the chosen active sets in order and clears the others', async () => {
      const prisma = createPrisma({});
      const sets = withSets(prisma, setDelegate());
      const repository = createPrismaSocialConnectionRepository({ prisma });
      await repository.setActiveAccountSets!({ userId: 'owner-a', setNumbers: [3, 1], now: '2026-11-14T06:00:00.000Z' });
      expect(sets.updateMany).toHaveBeenCalledWith({ where: { userId: 'owner-a' }, data: { activeSelectedAt: null } });
      expect(sets.upsert).toHaveBeenCalledWith({
        where: { userId_setNumber: { userId: 'owner-a', setNumber: 3 } },
        create: { userId: 'owner-a', setNumber: 3, activeSelectedAt: new Date('2026-11-14T06:00:00.000Z') },
        update: { activeSelectedAt: new Date('2026-11-14T06:00:00.000Z') }
      });
      expect(sets.upsert).toHaveBeenCalledWith({
        where: { userId_setNumber: { userId: 'owner-a', setNumber: 1 } },
        create: { userId: 'owner-a', setNumber: 1, activeSelectedAt: new Date('2026-11-14T05:59:59.999Z') },
        update: { activeSelectedAt: new Date('2026-11-14T05:59:59.999Z') }
      });
    });

    it.each([['  Shop A  ', 'Shop A'], [undefined, null], ['   ', null]])('renames a set (%j)', async (name, stored) => {
      const prisma = createPrisma({});
      const sets = withSets(prisma, setDelegate());
      const repository = createPrismaSocialConnectionRepository({ prisma });
      await repository.renameAccountSet!({ userId: 'owner-a', setNumber: 2, ...(name !== undefined ? { name } : {}) });
      expect(sets.upsert).toHaveBeenCalledWith({
        where: { userId_setNumber: { userId: 'owner-a', setNumber: 2 } },
        create: { userId: 'owner-a', setNumber: 2, name: stored },
        update: { name: stored }
      });
    });

    it('offers no set writes without the account-set table and still lists connections', async () => {
      const prisma = createPrisma({ findMany: vi.fn().mockResolvedValue([row('first', 1)]) });
      const repository = createPrismaSocialConnectionRepository({ prisma });
      expect(repository.setActiveAccountSets).toBeUndefined();
      expect(repository.renameAccountSet).toBeUndefined();
      await expect(repository.listAccountSets('owner-a')).resolves.toEqual([]);
      await expect(repository.listConnections({ userId: 'owner-a' })).resolves.toHaveLength(1);
    });

    it('removes set settings with account deletion', async () => {
      const prisma = createPrisma({});
      const sets = withSets(prisma, setDelegate());
      const repository = createPrismaSocialConnectionRepository({ prisma });
      await repository.deleteAllForUser!('owner-a');
      expect(sets.deleteMany).toHaveBeenCalledWith({ where: { userId: 'owner-a' } });
    });
  });
});

describe('Prisma PostProxy connection state', () => {
  const groupRow = { setNumber: 1, groupId: 'grp_1', createdAt: new Date('2026-11-22T10:00:00.000Z') };
  const withGroups = (groups: Record<string, unknown>, attempts: Record<string, unknown> = {}) => {
    const prisma = createPrisma({}, {}, attempts);
    const delegate = {
      findMany: vi.fn().mockResolvedValue([groupRow]),
      findUnique: vi.fn().mockResolvedValue(null),
      create: vi.fn().mockResolvedValue(groupRow),
      deleteMany: vi.fn().mockResolvedValue({ count: 1 }),
      ...groups
    };
    prisma.postProxyProfileGroup = delegate as unknown as NonNullable<PrismaSocialConnectionClient['postProxyProfileGroup']>;
    // Transactions see the same delegates, the group one included.
    prisma.$transaction = vi.fn(async (operation) => operation(prisma)) as unknown as PrismaSocialConnectionClient['$transaction'];
    return { prisma, delegate, repository: createPrismaSocialConnectionRepository({ prisma }) };
  };

  it('saves a set group in an owner transaction and keeps the first one on a race', async () => {
    const { prisma, delegate, repository } = withGroups({});
    await expect(repository.savePostProxyGroup!({ userId: 'owner-a', setNumber: 1, groupId: 'grp_1' }))
      .resolves.toEqual({ setNumber: 1, groupId: 'grp_1', createdAt: '2026-11-22T10:00:00.000Z' });
    expect(prisma.$transaction).toHaveBeenCalled();
    expect(delegate.create).toHaveBeenCalledWith({
      data: { userId: 'owner-a', setNumber: 1, groupId: 'grp_1' }, select: { setNumber: true, groupId: true, createdAt: true }
    });

    const race = withGroups({
      create: vi.fn().mockRejectedValue({ code: 'P2002' }),
      findUnique: vi.fn().mockResolvedValue({ ...groupRow, groupId: 'grp_winner' })
    });
    await expect(race.repository.savePostProxyGroup!({ userId: 'owner-a', setNumber: 1, groupId: 'grp_loser' }))
      .resolves.toMatchObject({ groupId: 'grp_winner' });
    const foreign = withGroups({ create: vi.fn().mockRejectedValue({ code: 'P2002' }) });
    await expect(foreign.repository.savePostProxyGroup!({ userId: 'owner-a', setNumber: 1, groupId: 'grp_taken' }))
      .rejects.toBeInstanceOf(PostPeerProfileOwnershipConflictError);
  });

  it('lists, compare-deletes and removes the groups with the account', async () => {
    const { delegate, repository } = withGroups({});
    await expect(repository.listPostProxyGroups!('owner-a')).resolves.toEqual([
      { setNumber: 1, groupId: 'grp_1', createdAt: '2026-11-22T10:00:00.000Z' }
    ]);
    await expect(repository.deletePostProxyGroup!({ userId: 'owner-a', setNumber: 1, groupId: 'grp_1' })).resolves.toBe(true);
    expect(delegate.deleteMany).toHaveBeenCalledWith({ where: { userId: 'owner-a', setNumber: 1, groupId: 'grp_1' } });
    await repository.deleteAllForUser!('owner-a');
    expect(delegate.deleteMany).toHaveBeenLastCalledWith({ where: { userId: 'owner-a' } });
  });

  it('pages groups with their cleanup state, updates it by group and removes a set in one owner transaction', async () => {
    const cleanupRow = {
      ...groupRow, userId: 'owner-a', lockedSince: new Date('2026-11-23T10:00:00.000Z'), unhealthySince: null,
      cleanupWarnedAt: new Date('2026-11-24T10:00:00.000Z'), cleanupWarnReason: 'SET_LOCKED'
    };
    const findMany = vi.fn().mockResolvedValue([cleanupRow, { ...cleanupRow, setNumber: 2, cleanupWarnReason: 'SURPRISE' }]);
    const updateMany = vi.fn().mockResolvedValue({ count: 1 });
    const { prisma, delegate, repository } = withGroups({ findMany, updateMany });

    await expect(repository.listPostProxyGroupsForCleanup!({ afterUserId: 'owner-0', limit: 100 })).resolves.toEqual([
      {
        userId: 'owner-a', setNumber: 1, groupId: 'grp_1', createdAt: '2026-11-22T10:00:00.000Z',
        lockedSince: '2026-11-23T10:00:00.000Z', cleanupWarnedAt: '2026-11-24T10:00:00.000Z', cleanupWarnReason: 'SET_LOCKED'
      },
      // An unknown stored reason reads as not warned for that reason.
      {
        userId: 'owner-a', setNumber: 2, groupId: 'grp_1', createdAt: '2026-11-22T10:00:00.000Z',
        lockedSince: '2026-11-23T10:00:00.000Z', cleanupWarnedAt: '2026-11-24T10:00:00.000Z'
      }
    ]);
    const select = {
      userId: true, setNumber: true, groupId: true, createdAt: true,
      lockedSince: true, unhealthySince: true, emptySeenAt: true, cleanupWarnedAt: true, cleanupWarnReason: true,
      cleanupDeleteAfter: true
    };
    expect(findMany).toHaveBeenCalledWith({
      where: { userId: { gt: 'owner-0' } }, orderBy: [{ userId: 'asc' }, { setNumber: 'asc' }], take: 100, select
    });
    await repository.listPostProxyGroupsForCleanup!({ userId: 'owner-a', limit: 50 });
    expect(findMany).toHaveBeenLastCalledWith(expect.objectContaining({ where: { userId: 'owner-a' }, take: 50 }));

    await expect(repository.updatePostProxyGroupCleanup!({
      userId: 'owner-a', setNumber: 1, groupId: 'grp_1',
      patch: { unhealthySince: '2026-11-25T10:00:00.000Z', cleanupWarnedAt: null, cleanupWarnReason: null }
    })).resolves.toBe(true);
    expect(updateMany).toHaveBeenCalledWith({
      where: { userId: 'owner-a', setNumber: 1, groupId: 'grp_1' },
      data: { unhealthySince: new Date('2026-11-25T10:00:00.000Z'), cleanupWarnedAt: null, cleanupWarnReason: null }
    });

    await expect(repository.removePostProxyGroupSet!({ userId: 'owner-a', setNumber: 2, groupId: 'grp_2' })).resolves.toBe(true);
    expect(prisma.$transaction).toHaveBeenCalled();
    expect(delegate.deleteMany).toHaveBeenCalledWith({ where: { userId: 'owner-a', setNumber: 2, groupId: 'grp_2' } });
    expect(prisma.socialConnection.deleteMany).toHaveBeenCalledWith({ where: { userId: 'owner-a', setNumber: 2, provider: 'POSTPROXY' } });
    expect(prisma.socialConnectAttempt.deleteMany).toHaveBeenCalledWith({ where: { userId: 'owner-a', profileId: 'grp_2' } });

    // A group record that no longer names the group removes nothing else.
    const replaced = withGroups({ deleteMany: vi.fn().mockResolvedValue({ count: 0 }) });
    await expect(replaced.repository.removePostProxyGroupSet!({ userId: 'owner-a', setNumber: 2, groupId: 'grp_2' })).resolves.toBe(false);
    expect(replaced.prisma.socialConnection.deleteMany).not.toHaveBeenCalled();
  });

  it('stores a cleanup warning only while none is stored, and reads live connect attempts into a group', async () => {
    const updateMany = vi.fn().mockResolvedValueOnce({ count: 1 }).mockResolvedValueOnce({ count: 0 });
    const findMany = vi.fn().mockResolvedValue([{
      ...groupRow, userId: 'owner-a', lockedSince: null, unhealthySince: null,
      emptySeenAt: new Date('2026-11-23T10:00:00.000Z'), cleanupWarnedAt: new Date('2026-11-24T10:00:00.000Z'),
      cleanupWarnReason: 'SET_LOCKED', cleanupDeleteAfter: new Date('2026-11-27T10:00:00.000Z')
    }]);
    const { prisma, repository } = withGroups({ updateMany, findMany });
    const write = {
      userId: 'owner-a', setNumber: 1, groupId: 'grp_1', onlyIfNotWarned: true,
      patch: {
        cleanupWarnedAt: '2026-11-24T10:00:00.000Z', cleanupWarnReason: 'SET_LOCKED' as const,
        cleanupDeleteAfter: '2026-11-27T10:00:00.000Z', emptySeenAt: null
      }
    };
    await expect(repository.updatePostProxyGroupCleanup!(write)).resolves.toBe(true);
    expect(updateMany).toHaveBeenCalledWith({
      where: { userId: 'owner-a', setNumber: 1, groupId: 'grp_1', cleanupWarnedAt: null },
      data: {
        cleanupWarnedAt: new Date('2026-11-24T10:00:00.000Z'), cleanupWarnReason: 'SET_LOCKED',
        cleanupDeleteAfter: new Date('2026-11-27T10:00:00.000Z'), emptySeenAt: null
      }
    });
    // Another instance stored it first.
    await expect(repository.updatePostProxyGroupCleanup!(write)).resolves.toBe(false);
    await expect(repository.listPostProxyGroupsForCleanup!({ userId: 'owner-a', limit: 10 })).resolves.toEqual([
      expect.objectContaining({
        emptySeenAt: '2026-11-23T10:00:00.000Z', cleanupWarnedAt: '2026-11-24T10:00:00.000Z',
        cleanupDeleteAfter: '2026-11-27T10:00:00.000Z'
      })
    ]);

    const findUnique = prisma.socialConnectAttempt.findUnique as unknown as ReturnType<
      typeof vi.fn<(args: { where: { userId_platform: { platform: string } } }) => Promise<unknown>>
    >;
    findUnique.mockReset();
    findUnique.mockImplementation(async ({ where }: { where: { userId_platform: { platform: string } } }) =>
      where.userId_platform.platform === 'INSTAGRAM_REELS'
        ? { ...attemptRow, platform: 'INSTAGRAM_REELS', profileId: 'grp_1', expiresAt: new Date('2026-11-22T10:10:00.000Z') }
        : null);
    await expect(repository.hasLivePostProxyConnectAttempt!({ userId: 'owner-a', groupId: 'grp_1', now: '2026-11-22T10:05:00.000Z' }))
      .resolves.toBe(true);
    expect(findUnique).toHaveBeenCalledWith({ where: { userId_platform: { userId: 'owner-a', platform: 'TIKTOK' } } });
    await expect(repository.hasLivePostProxyConnectAttempt!({ userId: 'owner-a', groupId: 'grp_1', now: '2026-11-22T10:10:00.000Z' }))
      .resolves.toBe(false);
    await expect(repository.hasLivePostProxyConnectAttempt!({ userId: 'owner-a', groupId: 'grp_2', now: '2026-11-22T10:05:00.000Z' }))
      .resolves.toBe(false);
  });

  it('stores a PostProxy attempt and records its return result only while it is live', async () => {
    const stored = {
      ...attemptRow, platform: 'FACEBOOK_REELS', setNumber: 2, baselineIntegrationIds: [], provider: 'POSTPROXY',
      returnTokenHash: 'return-hash', returnTarget: 'android-staging',
      providerResult: { status: 'failed', errorCode: 'surprise', platformId: 'fb-1' },
      expiresAt: new Date('2026-11-22T10:10:00.000Z')
    };
    const updateMany = vi.fn().mockResolvedValue({ count: 1 });
    const { prisma, repository } = withGroups({}, { findUnique: vi.fn().mockResolvedValue(stored), updateMany });
    await repository.beginConnectAttempt({
      userId: 'owner-a', platform: 'FACEBOOK_REELS', setNumber: 2, profileId: 'grp_2', nonceHash: 'hash-a',
      expiresAt: '2026-11-22T10:10:00.000Z', baselineIntegrationIds: [], provider: 'POSTPROXY',
      returnTokenHash: 'return-hash', returnTarget: 'android-staging'
    });
    expect(prisma.socialConnectAttempt.upsert).toHaveBeenCalledWith(expect.objectContaining({
      update: expect.objectContaining({
        provider: 'POSTPROXY', returnTokenHash: 'return-hash', returnTarget: 'android-staging', providerResult: Prisma.DbNull
      })
    }));

    const result = { status: 'connected' as const, profileId: 'prof_1' };
    await expect(repository.recordConnectAttemptReturn!({ returnTokenHash: 'return-hash', result, now: '2026-11-22T10:01:00.000Z' }))
      .resolves.toMatchObject({
        provider: 'POSTPROXY', returnTarget: 'android-staging', setNumber: 2,
        // A stored unknown code reads as unknown.
        providerResult: { status: 'failed', errorCode: 'unknown', platformId: 'fb-1' }
      });
    expect(updateMany).toHaveBeenCalledWith({
      where: { returnTokenHash: 'return-hash', expiresAt: { gt: new Date('2026-11-22T10:01:00.000Z') } },
      data: { providerResult: result }
    });
    updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(repository.recordConnectAttemptReturn!({ returnTokenHash: 'return-hash', result, now: '2026-11-22T10:11:00.000Z' }))
      .resolves.toBeUndefined();
    await expect(repository.recordConnectAttemptReturn!({ returnTokenHash: 'return-hash', now: '2026-11-22T10:11:00.000Z' }))
      .resolves.toBeUndefined();
  });

  // A refresh without the nonce (the app lost it) reads these.
  it('lists the owner\'s unexpired attempts in one query, and only with findMany', async () => {
    const findMany = vi.fn().mockResolvedValue([
      { ...attemptRow, platform: 'YOUTUBE_SHORTS', setNumber: 2, provider: 'POSTPROXY', baselineIntegrationIds: [],
        returnTokenHash: 'return-hash', returnTarget: null, providerResult: null },
      { ...attemptRow, setNumber: 1, provider: 'POSTPEER', returnTokenHash: null, returnTarget: null, providerResult: null },
      // A platform this build does not know is skipped.
      { ...attemptRow, platform: 'SHOPEE_VIDEO', nonceHash: 'hash-shopee' }
    ]);
    const { repository } = withGroups({}, { findMany });
    await expect(repository.listLiveConnectAttempts!({ userId: 'owner-a', now: '2026-10-23T10:01:00.000Z' }))
      .resolves.toEqual([
        { userId: 'owner-a', platform: 'TIKTOK', setNumber: 1, profileId: 'profile-a', nonceHash: 'hash-a',
          expiresAt: '2026-10-23T10:15:00.000Z', baselineIntegrationIds: ['integration-old'] },
        { userId: 'owner-a', platform: 'YOUTUBE_SHORTS', setNumber: 2, profileId: 'profile-a', nonceHash: 'hash-a',
          expiresAt: '2026-10-23T10:15:00.000Z', baselineIntegrationIds: [], provider: 'POSTPROXY',
          returnTokenHash: 'return-hash' }
      ]);
    expect(findMany).toHaveBeenCalledExactlyOnceWith({
      where: { userId: 'owner-a', expiresAt: { gt: new Date('2026-10-23T10:01:00.000Z') } }
    });
    // Older test doubles without findMany keep a refresh as it was.
    expect(createPrismaSocialConnectionRepository({ prisma: createPrisma({}) }).listLiveConnectAttempts).toBeUndefined();
  });

  it.each(['ios', 'ios-staging'])('reads a stored iPhone %s return target back', async (returnTarget) => {
    const stored = {
      ...attemptRow, baselineIntegrationIds: [], provider: 'POSTPROXY', returnTokenHash: 'return-hash', returnTarget,
      providerResult: null, expiresAt: new Date('2026-11-22T10:10:00.000Z')
    };
    const { repository } = withGroups({}, {
      findUnique: vi.fn().mockResolvedValue(stored), updateMany: vi.fn().mockResolvedValue({ count: 1 })
    });
    await expect(repository.recordConnectAttemptReturn!({ returnTokenHash: 'return-hash', now: '2026-11-22T10:01:00.000Z' }))
      .resolves.toMatchObject({ provider: 'POSTPROXY', returnTarget });
  });

  it('drops a stored return target this build does not know', async () => {
    const stored = {
      ...attemptRow, baselineIntegrationIds: [], provider: 'POSTPROXY', returnTokenHash: 'return-hash',
      returnTarget: 'windows', providerResult: null, expiresAt: new Date('2026-11-22T10:10:00.000Z')
    };
    const { repository } = withGroups({}, {
      findUnique: vi.fn().mockResolvedValue(stored), updateMany: vi.fn().mockResolvedValue({ count: 1 })
    });
    const attempt = await repository.recordConnectAttemptReturn!({ returnTokenHash: 'return-hash', now: '2026-11-22T10:01:00.000Z' });
    expect(attempt).toMatchObject({ provider: 'POSTPROXY' });
    expect(attempt).not.toHaveProperty('returnTarget');
  });

  it('keeps the Facebook Page a transfer was offered for in the stored result', async () => {
    const stored = {
      ...attemptRow, platform: 'FACEBOOK_REELS', baselineIntegrationIds: [], provider: 'POSTPROXY',
      returnTokenHash: 'return-hash', returnTarget: null,
      providerResult: { status: 'connected', profileId: 'prof_1', chosenPageId: 'page-1' },
      expiresAt: new Date('2026-11-22T10:10:00.000Z')
    };
    const { repository } = withGroups({}, {
      findUnique: vi.fn().mockResolvedValue(stored), updateMany: vi.fn().mockResolvedValue({ count: 1 })
    });
    await expect(repository.getConnectAttempt({ userId: stored.userId, nonceHash: stored.nonceHash }))
      .resolves.toMatchObject({ providerResult: { status: 'connected', profileId: 'prof_1', chosenPageId: 'page-1' } });
  });

  it('maps PostProxy rows and writes their provider fields', async () => {
    const connectedAt = new Date('2026-11-22T10:00:00.000Z');
    const row = {
      id: 'c1', userId: 'owner-a', platform: 'FACEBOOK_REELS', setNumber: 1, provider: 'POSTPROXY',
      postPeerAccountId: 'prof_1', displayName: 'Shop', externalAccountId: 'page-1', providerPlacementId: 'page-1',
      connectedAt, updatedAt: connectedAt
    };
    const upsert = vi.fn().mockResolvedValue(row);
    const prisma = createPrisma({ upsert, findMany: vi.fn().mockResolvedValue([row]) });
    const repository = createPrismaSocialConnectionRepository({ prisma });
    await expect(repository.listConnections({ userId: 'owner-a' })).resolves.toEqual([expect.objectContaining({
      provider: 'POSTPROXY', providerPlacementId: 'page-1', externalAccountId: 'page-1'
    })]);
    await repository.upsert({
      userId: 'owner-a', platform: 'FACEBOOK_REELS', provider: 'POSTPROXY', postPeerAccountId: 'prof_1',
      externalAccountId: 'page-1', providerPlacementId: 'page-1', displayName: 'Shop'
    });
    expect(upsert).toHaveBeenCalledWith(expect.objectContaining({
      update: {
        provider: 'POSTPROXY', postPeerAccountId: 'prof_1', displayName: 'Shop', externalAccountId: 'page-1',
        providerPlacementId: 'page-1', providerDisconnectedAt: null, accountKind: null
      }
    }));
  });
});

describe('Prisma direct TikTok connections', () => {
  const connectedAt = new Date('2026-11-26T00:00:00.000Z');
  const tikTokRow = {
    id: 'c-tt', userId: 'owner-a', platform: 'TIKTOK', setNumber: 1, provider: 'TIKTOK',
    postPeerAccountId: 'tiktok:open-1', displayName: 'Mina', externalAccountId: 'open-1', providerPlacementId: null,
    connectedAt, updatedAt: connectedAt
  };
  const sealed = {
    openId: 'open-1', keyVersion: 1, scopes: ['user.info.basic', 'video.publish', 'video.upload'],
    accessTokenSealed: 'v1.a.b.c', accessExpiresAt: '2026-11-26T02:00:00.000Z',
    refreshTokenSealed: 'v1.d.e.f', refreshExpiresAt: '2027-05-25T00:00:00.000Z'
  };
  const withCredentials = (row: typeof tikTokRow, attempt: Record<string, unknown> = {}) => {
    const order: string[] = [];
    const prisma = createPrisma({ upsert: vi.fn(async () => { order.push('connection'); return row; }) }, {}, {
      findUnique: vi.fn().mockResolvedValue({ ...attemptRow, profileId: 'tiktok-direct', baselineIntegrationIds: [], provider: 'TIKTOK', ...attempt }),
      deleteMany: vi.fn(async () => { order.push('consume'); return { count: 1 }; })
    });
    const tikTokCredential = {
      findUnique: vi.fn(), findMany: vi.fn(), updateMany: vi.fn(),
      upsert: vi.fn(async () => { order.push('credential'); return {}; }),
      deleteMany: vi.fn(async () => { order.push('credential-delete'); return { count: 1 }; })
    };
    prisma.tikTokCredential = tikTokCredential;
    prisma.$transaction = vi.fn(async (operation) => operation(prisma)) as unknown as PrismaSocialConnectionClient['$transaction'];
    return { order, tikTokCredential, repository: createPrismaSocialConnectionRepository({ prisma }) };
  };
  const directCompletion: CompleteSocialConnectAttemptInput = {
    userId: 'owner-a', platform: 'TIKTOK', profileId: 'tiktok-direct', nonceHash: 'hash-a', now: '2026-10-23T10:01:00.000Z',
    integration: { provider: 'TIKTOK', postPeerAccountId: 'tiktok:open-1', externalAccountId: 'open-1', displayName: 'Mina' },
    tikTokCredential: sealed
  };

  it('writes the connection and its sealed credential in the attempt transaction', async () => {
    const { order, tikTokCredential, repository } = withCredentials(tikTokRow);
    await expect(repository.completeConnectAttempt(directCompletion)).resolves.toMatchObject({ provider: 'TIKTOK', id: 'c-tt' });
    expect(order).toEqual(['consume', 'connection', 'credential']);
    expect(tikTokCredential.upsert).toHaveBeenCalledWith({
      where: { connectionId: 'c-tt' },
      create: expect.objectContaining({
        connectionId: 'c-tt', userId: 'owner-a', openId: 'open-1', accessTokenSealed: 'v1.a.b.c',
        accessExpiresAt: new Date(sealed.accessExpiresAt), refreshExpiresAt: new Date(sealed.refreshExpiresAt)
      }),
      update: expect.not.objectContaining({ connectionId: expect.anything() })
    });
  });

  it('refuses a credential for any other provider', async () => {
    const { repository } = withCredentials(tikTokRow);
    await expect(repository.completeConnectAttempt({
      ...directCompletion, integration: { ...directCompletion.integration, provider: 'POSTPROXY' }
    })).rejects.toThrow('TikTok credentials belong to a direct TikTok connection only');
  });

  it('drops the credential when the TikTok slot is rewritten to another provider or account', async () => {
    const { tikTokCredential, repository } = withCredentials({ ...tikTokRow, provider: 'POSTPROXY', postPeerAccountId: 'prof_1' });
    await repository.upsert({ userId: 'owner-a', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: 'prof_1', externalAccountId: 'tt-1' });
    expect(tikTokCredential.deleteMany).toHaveBeenLastCalledWith({ where: { connectionId: 'c-tt' } });
    await repository.upsert({ userId: 'owner-a', platform: 'TIKTOK', provider: 'TIKTOK', postPeerAccountId: 'tiktok:open-1', externalAccountId: 'open-1' });
    expect(tikTokCredential.deleteMany).toHaveBeenLastCalledWith({ where: { connectionId: 'c-tt', openId: { not: 'open-1' } } });
    // Other platforms never touch the credential table.
    tikTokCredential.deleteMany.mockClear();
    const other = withCredentials({ ...tikTokRow, platform: 'YOUTUBE_SHORTS', provider: 'POSTPROXY' });
    await other.repository.upsert({ userId: 'owner-a', platform: 'YOUTUBE_SHORTS', provider: 'POSTPROXY', postPeerAccountId: 'prof_y' });
    expect(other.tikTokCredential.deleteMany).not.toHaveBeenCalled();
  });

  it('maps TIKTOK rows and a sealed code result', async () => {
    const { repository } = withCredentials(tikTokRow, {
      returnTokenHash: 'return-hash', providerResult: { status: 'authorized', codeSealed: 'v1.x.y.z' },
      expiresAt: new Date('2026-11-26T00:10:00.000Z')
    });
    await expect(repository.getConnectAttempt({ userId: 'owner-a', nonceHash: 'hash-a' })).resolves.toMatchObject({
      provider: 'TIKTOK', profileId: 'tiktok-direct', providerResult: { status: 'authorized', codeSealed: 'v1.x.y.z' }
    });
    const empty = withCredentials(tikTokRow, { providerResult: { status: 'authorized' } });
    await expect(empty.repository.getConnectAttempt({ userId: 'owner-a', nonceHash: 'hash-a' }))
      .resolves.not.toHaveProperty('providerResult');
  });
});

describe('Prisma provider-side disconnects (PostProxy profile webhooks)', () => {
  const at = new Date('2026-12-15T09:00:00.000Z');
  const proxyRow = (overrides: Record<string, unknown> = {}) => ({
    id: 'c1', userId: 'owner-a', platform: 'INSTAGRAM_REELS', setNumber: 2, provider: 'POSTPROXY',
    postPeerAccountId: 'prof_1', displayName: 'Shop', externalAccountId: 'ig-1', providerPlacementId: null,
    providerDisconnectedAt: null, connectedAt: at, updatedAt: at, ...overrides
  });
  const mark = (disconnectedAt: string | null) => ({
    userId: 'owner-a', connectionId: 'c1', postPeerAccountId: 'prof_1', disconnectedAt
  });

  it('maps the stored date only when set', async () => {
    const prisma = createPrisma({ findMany: vi.fn().mockResolvedValue([
      proxyRow({ providerDisconnectedAt: new Date('2026-12-15T08:00:00.000Z') }),
      proxyRow({ id: 'c2', platform: 'TIKTOK', postPeerAccountId: 'prof_2' })
    ]) });
    const [marked, plain] = await createPrismaSocialConnectionRepository({ prisma }).listConnections({ userId: 'owner-a' });
    expect(marked).toMatchObject({ id: 'c1', providerDisconnectedAt: '2026-12-15T08:00:00.000Z' });
    expect(plain).not.toHaveProperty('providerDisconnectedAt');
  });

  it('finds a PostProxy row by its unique profile id and never a PostPeer row', async () => {
    const findUnique = vi.fn().mockResolvedValueOnce(proxyRow()).mockResolvedValueOnce(proxyRow({ provider: 'POSTPEER' }))
      .mockResolvedValueOnce(null);
    const prisma = createPrisma({ findUnique, updateMany: vi.fn() });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.findPostProxyConnectionByProfileId!('prof_1')).resolves.toMatchObject({
      id: 'c1', userId: 'owner-a', provider: 'POSTPROXY', setNumber: 2
    });
    await expect(repository.findPostProxyConnectionByProfileId!('prof_1')).resolves.toBeUndefined();
    await expect(repository.findPostProxyConnectionByProfileId!('prof_x')).resolves.toBeUndefined();
    expect(findUnique).toHaveBeenCalledWith({
      where: { postPeerAccountId: 'prof_1' }, select: expect.objectContaining({ providerDisconnectedAt: true })
    });
  });

  it('sets the date only while none is stored and clears it only while one is, under the owner lock', async () => {
    const order: string[] = [];
    const updateMany = vi.fn(async () => { order.push('update'); return { count: 1 }; });
    const prisma = createPrisma({ updateMany });
    prisma.managedUploadOwner.updateMany = vi.fn(async () => { order.push('owner-lock'); return { count: 1 }; });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.setProviderDisconnected!(mark('2026-12-15T09:00:00.000Z'))).resolves.toBe(true);
    expect(updateMany).toHaveBeenLastCalledWith({
      where: { id: 'c1', userId: 'owner-a', postPeerAccountId: 'prof_1', provider: 'POSTPROXY', providerDisconnectedAt: null },
      data: { providerDisconnectedAt: at }
    });
    await expect(repository.setProviderDisconnected!(mark(null))).resolves.toBe(true);
    expect(updateMany).toHaveBeenLastCalledWith({
      where: { id: 'c1', userId: 'owner-a', postPeerAccountId: 'prof_1', provider: 'POSTPROXY', providerDisconnectedAt: { not: null } },
      data: { providerDisconnectedAt: null }
    });
    expect(order).toEqual(['owner-lock', 'update', 'owner-lock', 'update']);

    // A row already marked (or already cleared, or replaced) changes nothing.
    updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(repository.setProviderDisconnected!(mark('2026-12-15T09:05:00.000Z'))).resolves.toBe(false);
  });

  it.each(['DELETING', 'DELETED'] as const)('never writes the date after the owner becomes %s', async (status) => {
    const updateMany = vi.fn().mockResolvedValue({ count: 1 });
    const prisma = createPrisma({ updateMany });
    prisma.managedUploadOwner.upsert = vi.fn().mockResolvedValue({ status });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.setProviderDisconnected!(mark('2026-12-15T09:00:00.000Z')))
      .rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
    expect(updateMany).not.toHaveBeenCalled();
  });

  it('offers neither method to an older client without updateMany', () => {
    const repository = createPrismaSocialConnectionRepository({ prisma: createPrisma({}) });
    expect(repository.findPostProxyConnectionByProfileId).toBeUndefined();
    expect(repository.setProviderDisconnected).toBeUndefined();
  });

  it('keeps the stored date when a refresh only renames the same profile', async () => {
    const upsert = vi.fn().mockResolvedValue(proxyRow({ displayName: 'Shop 2', providerDisconnectedAt: at }));
    const prisma = createPrisma({ findUnique: vi.fn().mockResolvedValue(proxyRow({ providerDisconnectedAt: at })), upsert });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await expect(repository.reconcileExistingConnection({
      userId: 'owner-a', platform: 'INSTAGRAM_REELS', expectedPostPeerAccountId: 'prof_1', expectedExternalAccountId: 'ig-1',
      integration: { provider: 'POSTPROXY', postPeerAccountId: 'prof_1', externalAccountId: 'ig-1', displayName: 'Shop 2' }
    })).resolves.toMatchObject({ displayName: 'Shop 2', providerDisconnectedAt: at.toISOString() });
    const [[args]] = upsert.mock.calls as unknown as Array<[{ update: Record<string, unknown>; create: Record<string, unknown> }]>;
    expect(args.update).not.toHaveProperty('providerDisconnectedAt');
    expect(args.create).not.toHaveProperty('providerDisconnectedAt');
  });

  it('clears the stored date when a connect completes into the slot with the same profile', async () => {
    const upsert = vi.fn().mockResolvedValue(proxyRow());
    const attempt = {
      ...attemptRow, platform: 'INSTAGRAM_REELS', setNumber: 2, profileId: 'grp_2', baselineIntegrationIds: [], provider: 'POSTPROXY',
      expiresAt: new Date('2026-12-15T09:10:00.000Z')
    };
    const prisma = createPrisma({ upsert }, {}, {
      findUnique: vi.fn().mockResolvedValue(attempt), deleteMany: vi.fn().mockResolvedValue({ count: 1 })
    });
    const repository = createPrismaSocialConnectionRepository({ prisma });

    await repository.completeConnectAttempt({
      userId: 'owner-a', platform: 'INSTAGRAM_REELS', setNumber: 2, profileId: 'grp_2', nonceHash: 'hash-a',
      now: '2026-12-15T09:01:00.000Z',
      integration: { provider: 'POSTPROXY', postPeerAccountId: 'prof_1', externalAccountId: 'ig-1', displayName: 'Shop' }
    });
    expect(upsert).toHaveBeenCalledWith(expect.objectContaining({
      update: expect.objectContaining({ postPeerAccountId: 'prof_1', providerDisconnectedAt: null })
    }));
  });
});
