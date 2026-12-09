import { describe, expect, it, vi } from 'vitest';

import { createPrismaSubscriptionRepository } from './prismaSubscriptionRepository.js';
import { withSubscriptionRepositoryFixture } from '../../../test/repositoryFixtures.js';

describe('createPrismaSubscriptionRepository', () => {
  it('reads an active Business row and writes Business without mapping it to Pro', async () => {
    const row = { userId: 'business-owner', plan: 'BUSINESS' as const, status: 'ACTIVE' as const,
      billingSubscriptionId: 'revenuecat:business-owner', currentPeriodEnd: new Date('2099-12-02T00:00:00Z'),
      updatedAt: new Date('2026-11-02T00:00:00Z') };
    const prisma = { subscription: { findUnique: vi.fn(async () => row), upsert: vi.fn(async () => row) } };
    const store = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });
    const user = { id: row.userId, provider: 'firebase' as const };
    expect(await store.getPlan(user)).toBe('BUSINESS');
    expect(await store.activatePlan(user, 'BUSINESS')).toMatchObject({ plan: 'BUSINESS', status: 'ACTIVE' });
    expect(prisma.subscription.upsert).toHaveBeenCalledWith(expect.objectContaining({
      where: { userId: row.userId },
      update: expect.objectContaining({ plan: 'BUSINESS' }),
      create: expect.objectContaining({ userId: row.userId, plan: 'BUSINESS' })
    }));
  });

  it('returns PRO for active Pro subscriptions', async () => {
    const prisma = {
      subscription: {
        findUnique: vi.fn().mockResolvedValue({
          plan: 'PRO',
          status: 'ACTIVE'
        })
      }
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await expect(repository.getPlan({ id: 'seller-1', provider: 'mock' })).resolves.toBe('PRO');
    expect(prisma.subscription.findUnique).toHaveBeenCalledWith({
      where: { userId: 'seller-1' },
      select: {
        plan: true,
        status: true,
        currentPeriodEnd: true
      }
    });
  });

  it('reads the stored row without the period-end check, for the scheduled-publish renewal grace', async () => {
    const currentPeriodEnd = new Date('2026-12-10T00:00:00.000Z');
    const prisma = {
      subscription: {
        findUnique: vi.fn()
          .mockResolvedValueOnce({ plan: 'PRO', status: 'ACTIVE', currentPeriodEnd })
          .mockResolvedValueOnce({ plan: 'STARTER', status: 'CANCELED', currentPeriodEnd: null })
          .mockResolvedValueOnce(null)
      }
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await expect(repository.readStoredSubscription!('seller-1')).resolves.toEqual({
      plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: '2026-12-10T00:00:00.000Z'
    });
    expect(prisma.subscription.findUnique).toHaveBeenCalledWith({
      where: { userId: 'seller-1' },
      select: { plan: true, status: true, currentPeriodEnd: true }
    });
    await expect(repository.readStoredSubscription!('seller-1')).resolves.toEqual({ plan: 'STARTER', status: 'CANCELED' });
    await expect(repository.readStoredSubscription!('seller-1')).resolves.toBeNull();
  });

  it('falls back to BASIC when the subscription is missing or inactive', async () => {
    const prisma = {
      subscription: {
        findUnique: vi.fn().mockResolvedValue({
          plan: 'PRO',
          status: 'CANCELED'
        })
      }
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await expect(repository.getPlan({ id: 'seller-1', provider: 'mock' })).resolves.toBe('BASIC');
  });

  it('upserts an active Pro subscription for a user', async () => {
    const updatedAt = new Date('2026-06-02T00:00:00.000Z');
    const prisma = {
      subscription: {
        findUnique: vi.fn(),
        upsert: vi.fn().mockResolvedValue({
          userId: 'seller-pro',
          plan: 'PRO',
          status: 'ACTIVE',
          billingSubscriptionId: 'google-play:android-purchase-token',
          currentPeriodEnd: new Date('2026-07-02T00:00:00.000Z'),
          updatedAt
        })
      }
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await expect(
      repository.activatePro(
        { id: 'seller-pro', provider: 'mock' },
        {
          billingSubscriptionId: 'google-play:android-purchase-token',
          currentPeriodEnd: '2026-07-02T00:00:00.000Z'
        }
      )
    ).resolves.toEqual({
      userId: 'seller-pro',
      plan: 'PRO',
      status: 'ACTIVE',
      billingSubscriptionId: 'google-play:android-purchase-token',
      currentPeriodEnd: '2026-07-02T00:00:00.000Z',
      updatedAt: '2026-06-02T00:00:00.000Z'
    });
    expect(prisma.subscription.upsert).toHaveBeenCalledWith({
      where: { userId: 'seller-pro' },
      update: {
        plan: 'PRO',
        status: 'ACTIVE',
        billingSubscriptionId: 'google-play:android-purchase-token',
        currentPeriodEnd: new Date('2026-07-02T00:00:00.000Z')
      },
      create: {
        userId: 'seller-pro',
        plan: 'PRO',
        status: 'ACTIVE',
        billingSubscriptionId: 'google-play:android-purchase-token',
        currentPeriodEnd: new Date('2026-07-02T00:00:00.000Z')
      },
      select: {
        userId: true,
        plan: true,
        status: true,
        billingSubscriptionId: true,
        currentPeriodEnd: true,
        updatedAt: true
      }
    });
  });

  it('clears a stale period end when lifetime access is explicit', async () => {
    const updatedAt = new Date('2026-07-15T00:00:00.000Z');
    const prisma = {
      subscription: {
        findUnique: vi.fn(),
        upsert: vi.fn().mockResolvedValue({
          userId: 'seller-lifetime',
          plan: 'PRO',
          status: 'ACTIVE',
          billingSubscriptionId: 'revenuecat:seller-lifetime',
          currentPeriodEnd: null,
          updatedAt
        })
      }
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await repository.activatePlan(
      { id: 'seller-lifetime', provider: 'firebase' },
      'PRO',
      {
        billingSubscriptionId: 'revenuecat:seller-lifetime',
        currentPeriodEnd: null
      }
    );

    expect(prisma.subscription.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        update: expect.objectContaining({ currentPeriodEnd: null }),
        create: expect.objectContaining({ currentPeriodEnd: null })
      })
    );
  });

  it('preserves the stored period end when an activation omits it', async () => {
    const updatedAt = new Date('2026-07-15T00:00:00.000Z');
    const prisma = {
      subscription: {
        findUnique: vi.fn(),
        upsert: vi.fn().mockResolvedValue({
          userId: 'seller-preserve-period',
          plan: 'PRO',
          status: 'ACTIVE',
          billingSubscriptionId: 'revenuecat:seller-preserve-period',
          currentPeriodEnd: new Date('2026-08-15T00:00:00.000Z'),
          updatedAt
        })
      }
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await repository.activatePlan(
      { id: 'seller-preserve-period', provider: 'firebase' },
      'PRO',
      { billingSubscriptionId: 'revenuecat:seller-preserve-period' }
    );

    const upsertCall = prisma.subscription.upsert.mock.calls[0]?.[0];
    expect(upsertCall.update).not.toHaveProperty('currentPeriodEnd');
    expect(upsertCall.create).not.toHaveProperty('currentPeriodEnd');
  });

  it('updates a subscription status by billing subscription id', async () => {
    const updatedAt = new Date('2026-06-03T00:00:00.000Z');
    const prisma = {
      subscription: {
        findUnique: vi.fn(),
        upsert: vi.fn(),
        update: vi.fn().mockResolvedValue({
          userId: 'seller-store',
          plan: 'PRO',
          status: 'CANCELED',
          billingSubscriptionId: 'google-play:android-purchase-token',
          currentPeriodEnd: null,
          updatedAt
        })
      }
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await expect(
      repository.updateStatusByBillingSubscriptionId({
        billingSubscriptionId: 'google-play:android-purchase-token',
        status: 'CANCELED'
      })
    ).resolves.toEqual({
      userId: 'seller-store',
      plan: 'PRO',
      status: 'CANCELED',
      billingSubscriptionId: 'google-play:android-purchase-token',
      updatedAt: '2026-06-03T00:00:00.000Z'
    });
    expect(prisma.subscription.update).toHaveBeenCalledWith({
      where: {
        billingSubscriptionId: 'google-play:android-purchase-token'
      },
      data: {
        status: 'CANCELED'
      },
      select: {
        userId: true,
        plan: true,
        status: true,
        billingSubscriptionId: true,
        currentPeriodEnd: true,
        updatedAt: true
      }
    });
  });

  it('persists a newer RevenueCat cursor in the same transaction as activation', async () => {
    const updatedAt = new Date('2026-08-13T00:00:00.000Z');
    const transaction = {
      user: {
        findUnique: vi.fn().mockResolvedValue({
          lastRevenueCatEventTimestampMs: 1_784_044_799_000n,
          lastRevenueCatEventId: 'event-revenuecat-older'
        }),
        update: vi.fn().mockResolvedValue({ id: 'seller-revenuecat-newer' })
      },
      subscription: {
        upsert: vi.fn().mockResolvedValue({
          userId: 'seller-revenuecat-newer',
          plan: 'PRO',
          status: 'ACTIVE',
          billingSubscriptionId: 'revenuecat:seller-revenuecat-newer',
          currentPeriodEnd: new Date('2100-01-01T00:00:00.000Z'),
          updatedAt
        }),
        update: vi.fn()
      }
    };
    const prisma = {
      ...transaction,
      $transaction: vi.fn(async (callback) => callback(transaction))
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await expect(
      repository.applyRevenueCatEvent({
        authUser: { id: 'seller-revenuecat-newer', provider: 'firebase' },
        billingSubscriptionId: 'revenuecat:seller-revenuecat-newer',
        plan: 'PRO',
        status: 'ACTIVE',
        eventId: 'event-revenuecat-newer',
        eventTimestampMs: 1_784_044_800_000,
        currentPeriodEnd: '2100-01-01T00:00:00.000Z'
      })
    ).resolves.toMatchObject({
      applied: true,
      subscription: { status: 'ACTIVE' }
    });
    expect(transaction.user.update).toHaveBeenCalledOnce();
    expect(transaction.subscription.upsert).toHaveBeenCalledOnce();
  });

  it('does not mutate a Prisma subscription for a stale RevenueCat event', async () => {
    const transaction = {
      user: {
        findUnique: vi.fn().mockResolvedValue({
          lastRevenueCatEventTimestampMs: 1_784_044_800_000n,
          lastRevenueCatEventId: 'event-revenuecat-newer'
        }),
        update: vi.fn()
      },
      subscription: {
        upsert: vi.fn(),
        update: vi.fn()
      }
    };
    const prisma = {
      ...transaction,
      $transaction: vi.fn(async (callback) => callback(transaction))
    };
    const repository = createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) });

    await expect(
      repository.applyRevenueCatEvent({
        authUser: { id: 'seller-revenuecat-stale', provider: 'firebase' },
        billingSubscriptionId: 'revenuecat:seller-revenuecat-stale',
        plan: 'PRO',
        status: 'CANCELED',
        eventId: 'event-revenuecat-older',
        eventTimestampMs: 1_784_044_799_000
      })
    ).resolves.toEqual({ applied: false, subscription: null });
    expect(transaction.user.update).not.toHaveBeenCalled();
    expect(transaction.subscription.update).not.toHaveBeenCalled();
  });

  describe('grace period extension', () => {
    const userId = 'seller-revenuecat-grace';
    const storedRow = {
      userId, plan: 'PRO' as const, status: 'ACTIVE' as const, billingSubscriptionId: `revenuecat:${userId}`,
      currentPeriodEnd: new Date('2026-07-09T00:00:00.000Z'), updatedAt: new Date('2026-06-09T00:00:00.000Z')
    };
    const createFixture = (row: typeof storedRow | null) => {
      const transaction = {
        user: {
          findUnique: vi.fn().mockResolvedValue({
            lastRevenueCatEventTimestampMs: 1_784_044_799_000n, lastRevenueCatEventId: 'event-revenuecat-older'
          }),
          update: vi.fn().mockResolvedValue({ id: userId })
        },
        subscription: {
          findUnique: vi.fn().mockResolvedValue(row),
          upsert: vi.fn().mockResolvedValue({ ...storedRow, currentPeriodEnd: new Date('2026-07-16T00:00:00.000Z') }),
          update: vi.fn()
        }
      };
      const prisma = { ...transaction, $transaction: vi.fn(async (callback) => callback(transaction)) };
      return { transaction, repository: createPrismaSubscriptionRepository({ prisma: withSubscriptionRepositoryFixture(prisma) }) };
    };
    const extend = (repository: ReturnType<typeof createFixture>['repository'], plan: 'PRO' | 'STARTER' = 'PRO') =>
      repository.applyRevenueCatEvent({
        authUser: { id: userId, provider: 'firebase' }, billingSubscriptionId: `revenuecat:${userId}`, plan,
        status: 'ACTIVE', eventId: 'event-revenuecat-grace', eventTimestampMs: 1_784_044_800_000,
        currentPeriodEnd: '2026-07-16T00:00:00.000Z', onlyExtendStoredPeriod: true
      });

    it('moves the period end of the stored row in the same transaction as the event order', async () => {
      const { transaction, repository } = createFixture(storedRow);

      await expect(extend(repository)).resolves.toMatchObject({
        applied: true, subscription: { plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: '2026-07-16T00:00:00.000Z' }
      });
      expect(transaction.subscription.findUnique).toHaveBeenCalledWith({
        where: { userId },
        select: { plan: true, status: true, currentPeriodEnd: true, billingSubscriptionId: true }
      });
      expect(transaction.user.update).toHaveBeenCalledOnce();
      expect(transaction.subscription.upsert).toHaveBeenCalledWith(expect.objectContaining({
        where: { userId },
        update: { plan: 'PRO', status: 'ACTIVE', billingSubscriptionId: `revenuecat:${userId}`,
          currentPeriodEnd: new Date('2026-07-16T00:00:00.000Z') }
      }));
    });

    it.each([
      ['no stored row', null, 'PRO'],
      ['another plan', storedRow, 'STARTER'],
      ['a canceled row', { ...storedRow, status: 'CANCELED' }, 'PRO'],
      ['another billing subscription', { ...storedRow, billingSubscriptionId: 'store:other' }, 'PRO'],
      ['no known period end', { ...storedRow, currentPeriodEnd: null }, 'PRO'],
      ['a later period end', { ...storedRow, currentPeriodEnd: new Date('2026-08-01T00:00:00.000Z') }, 'PRO']
    ] as const)('writes nothing for %s', async (_label, row, plan) => {
      const { transaction, repository } = createFixture(row as unknown as typeof storedRow | null);

      await expect(extend(repository, plan)).resolves.toEqual({ applied: false, subscription: null });
      expect(transaction.user.update).not.toHaveBeenCalled();
      expect(transaction.subscription.upsert).not.toHaveBeenCalled();
    });
  });
});
