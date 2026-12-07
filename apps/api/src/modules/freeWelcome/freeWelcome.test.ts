import { describe, expect, it, vi } from 'vitest';

import type { AuthUser } from '../auth/authTypes.js';
import {
  buildFreeWelcomePhoneHash,
  buildFreeWelcomeSummary,
  createFreeWelcomeService,
  createInMemoryFreeWelcomeGrantStore,
  deriveFreeWelcomePhoneKey,
  freeWelcomeAiCaptions,
  freeWelcomeDays,
  freeWelcomePostUnits,
  normalizeFreeWelcomePhoneNumber,
  readFreeWelcomePhoneValue,
  readFreeWelcomePostAllowance,
  type FreeWelcomeGrantStore
} from './freeWelcomeGrant.js';
import { createPrismaFreeWelcomeGrantRepository } from './prismaFreeWelcomeGrantRepository.js';

const startedAt = new Date('2026-12-07T10:00:00.000Z');
const expiresAt = '2027-01-06T10:00:00.000Z';
const member = (id: string, phoneNumber?: string, phoneVerified = true): AuthUser =>
  ({ id, provider: 'firebase', ...(phoneNumber ? { phoneNumber } : {}), phoneVerified });

describe('free welcome grant offer', () => {
  it('is 5 post units and 5 AI caption credits for 30 days', () => {
    expect({ freeWelcomePostUnits, freeWelcomeAiCaptions, freeWelcomeDays }).toEqual({
      freeWelcomePostUnits: 5, freeWelcomeAiCaptions: 5, freeWelcomeDays: 30
    });
  });
});

describe('free welcome phone code', () => {
  it('keeps only a keyed one-way code of the normalized E.164 number', () => {
    const key = deriveFreeWelcomePhoneKey('webhook-secret');
    const hash = buildFreeWelcomePhoneHash(key, '+66812345678');
    expect(hash).toMatch(/^[0-9a-f]{64}$/);
    expect(hash).not.toContain('812345678');
    expect(buildFreeWelcomePhoneHash(key, readFreeWelcomePhoneValue({ id: 'a', phoneNumber: '+66 81-234-5678' }))).toBe(hash);
    expect(buildFreeWelcomePhoneHash(key, readFreeWelcomePhoneValue({ id: 'b', phoneNumber: '0066812345678' }))).toBe(hash);
    // Another secret gives another code; no secret uses the development key.
    expect(buildFreeWelcomePhoneHash(deriveFreeWelcomePhoneKey('other-secret'), '+66812345678')).not.toBe(hash);
    expect(deriveFreeWelcomePhoneKey(undefined)).toEqual(deriveFreeWelcomePhoneKey(''));
    expect(deriveFreeWelcomePhoneKey('webhook-secret')).not.toEqual(Buffer.from('webhook-secret'));
  });

  it('counts a verified token without a usable number as the account itself', () => {
    expect(normalizeFreeWelcomePhoneNumber('not a number')).toBeUndefined();
    expect(readFreeWelcomePhoneValue({ id: 'seller-1' })).toBe('user:seller-1');
    expect(readFreeWelcomePhoneValue({ id: 'seller-1', phoneNumber: '12' })).toBe('user:seller-1');
    expect(readFreeWelcomePhoneValue({ id: 'seller-1', phoneNumber: '+84912345678' })).toBe('+84912345678');
  });
});

describe('free welcome service', () => {
  const setup = (store: FreeWelcomeGrantStore = createInMemoryFreeWelcomeGrantStore()) => {
    const claim = vi.spyOn(store, 'claim');
    return { store, claim, service: createFreeWelcomeService({ store, phoneKeySecret: 'secret' }) };
  };

  it('never claims for a paid plan or an unverified phone', async () => {
    const { service, claim } = setup();
    for (const plan of ['STARTER', 'PRO', 'BUSINESS'] as const) {
      expect(await service.read({ authUser: member('paid', '+66811111111'), plan, now: startedAt }))
        .toEqual({ status: 'NOT_APPLICABLE' });
    }
    expect(await service.read({ authUser: member('new', undefined, false), plan: 'BASIC', now: startedAt }))
      .toEqual({ status: 'PHONE_REQUIRED' });
    expect(claim).not.toHaveBeenCalled();
  });

  it('starts the grant the first time a verified Basic member is seen and ends it 30 days later', async () => {
    const { service } = setup();
    const first = await service.read({ authUser: member('seller', '+66811111111'), plan: 'BASIC', now: startedAt });
    expect(first).toEqual({ status: 'ACTIVE', grant: expect.objectContaining({
      userId: 'seller', startedAt: startedAt.toISOString(), expiresAt, postUnitsGranted: 5, aiCaptionsGranted: 5 }) });
    // Later reads keep the first start.
    const later = await service.read({ authUser: member('seller', '+66811111111'), plan: 'BASIC',
      now: new Date('2026-12-20T00:00:00.000Z') });
    expect(later).toMatchObject({ status: 'ACTIVE', grant: { startedAt: startedAt.toISOString(), expiresAt } });
    expect(await service.read({ authUser: member('seller', '+66811111111'), plan: 'BASIC',
      now: new Date('2027-01-06T09:59:59.999Z') })).toMatchObject({ status: 'ACTIVE' });
    expect(await service.read({ authUser: member('seller', '+66811111111'), plan: 'BASIC',
      now: new Date(expiresAt) })).toMatchObject({ status: 'EXPIRED', grant: { expiresAt } });
  });

  it('gives one grant per phone number, also after the account is deleted', async () => {
    const { service, store } = setup();
    await service.read({ authUser: member('first', '+66811111111'), plan: 'BASIC', now: startedAt });
    expect(await service.read({ authUser: member('second', '+66 81 111 1111'), plan: 'BASIC', now: startedAt }))
      .toEqual({ status: 'PHONE_ALREADY_USED' });
    await store.deleteAllForUser?.('first');
    expect(await service.read({ authUser: member('after-deletion', '+66811111111'), plan: 'BASIC', now: startedAt }))
      .toEqual({ status: 'PHONE_ALREADY_USED' });
    // The deleted account's grant did not follow a new account with another number.
    expect(await service.read({ authUser: member('first', '+66822222222'), plan: 'BASIC', now: startedAt }))
      .toMatchObject({ status: 'ACTIVE', grant: { userId: 'first' } });
  });

  it('gives one grant per account: a new number on the same account keeps the first grant', async () => {
    const { service } = setup();
    await service.read({ authUser: member('seller', '+66811111111'), plan: 'BASIC', now: startedAt });
    const changed = await service.read({ authUser: member('seller', '+66833333333'), plan: 'BASIC',
      now: new Date('2026-12-10T00:00:00.000Z') });
    expect(changed).toMatchObject({ status: 'ACTIVE', grant: { startedAt: startedAt.toISOString() } });
    // The new number was not used up by the change.
    expect(await service.read({ authUser: member('other', '+66833333333'), plan: 'BASIC', now: startedAt }))
      .toMatchObject({ status: 'ACTIVE', grant: { userId: 'other' } });
  });

  it('creates one grant for concurrent first reads of one account', async () => {
    const { service } = setup();
    const reads = await Promise.all(Array.from({ length: 5 }, (_, index) => service.read({
      authUser: member('seller', '+66811111111'), plan: 'BASIC', now: new Date(startedAt.getTime() + index)
    })));
    const starts = new Set(reads.map((read) => 'grant' in read ? read.grant.startedAt : undefined));
    expect(starts).toEqual(new Set([startedAt.toISOString()]));
  });

  it('summarizes each status for the app', () => {
    const grant = { phoneHash: 'h', userId: 'u', startedAt: startedAt.toISOString(), expiresAt,
      postUnitsGranted: 5, aiCaptionsGranted: 5 };
    expect(buildFreeWelcomeSummary({ status: 'ACTIVE', grant }, { postUnits: 2, aiCaptions: 7 })).toEqual({
      postUnits: 5, aiCaptions: 5, days: 30, status: 'ACTIVE', startedAt: startedAt.toISOString(), expiresAt,
      remainingPostUnits: 3, remainingAiCaptions: 0
    });
    expect(buildFreeWelcomeSummary({ status: 'EXPIRED', grant }, { postUnits: 1, aiCaptions: 1 })).toMatchObject({
      status: 'EXPIRED', startedAt: startedAt.toISOString(), expiresAt, remainingPostUnits: 0, remainingAiCaptions: 0
    });
    for (const status of ['NOT_APPLICABLE', 'PHONE_REQUIRED', 'PHONE_ALREADY_USED'] as const) {
      expect(buildFreeWelcomeSummary({ status }, { postUnits: 0, aiCaptions: 0 })).toEqual({
        postUnits: 5, aiCaptions: 5, days: 30, status, startedAt: null, expiresAt: null,
        remainingPostUnits: 0, remainingAiCaptions: 0
      });
    }
    expect(readFreeWelcomePostAllowance({ status: 'ACTIVE', grant }))
      .toEqual({ limit: 5, quotaWindow: { start: startedAt.toISOString(), end: expiresAt } });
    expect(readFreeWelcomePostAllowance({ status: 'EXPIRED', grant }))
      .toEqual({ limit: 0, quotaWindow: { start: startedAt.toISOString(), end: expiresAt } });
    expect(readFreeWelcomePostAllowance({ status: 'PHONE_ALREADY_USED' })).toEqual({ limit: 0 });
  });
});

describe('Prisma free welcome grant repository', () => {
  const row = (phoneHash: string, userId: string | null) => ({
    phoneHash, userId, startedAt, expiresAt: new Date(expiresAt), postUnitsGranted: 5, aiCaptionsGranted: 5
  });
  const input = { userId: 'seller', phoneHash: 'phone-a', startedAt: startedAt.toISOString(), expiresAt,
    postUnitsGranted: 5, aiCaptionsGranted: 5 };
  const uniqueViolation = Object.assign(new Error('Unique constraint failed'), { code: 'P2002' });

  it('returns the account grant, refuses a used number and creates otherwise', async () => {
    const findUnique = vi.fn(async ({ where }: { where: { userId: string } | { phoneHash: string } }) =>
      'userId' in where ? (where.userId === 'owner' ? row('phone-x', 'owner') : null)
        : (where.phoneHash === 'phone-used' ? row('phone-used', null) : null));
    const create = vi.fn(async ({ data }: { data: Omit<typeof input, 'startedAt' | 'expiresAt'> & {
      startedAt: Date; expiresAt: Date; } }) => ({ ...data, userId: data.userId }));
    const store = createPrismaFreeWelcomeGrantRepository({ prisma: { freeWelcomeGrant: { findUnique, create } } });
    expect(await store.claim({ ...input, userId: 'owner' })).toMatchObject({ ok: true, created: false,
      grant: { phoneHash: 'phone-x', userId: 'owner', expiresAt } });
    // A row whose account was deleted (userId null) still holds the number.
    expect(await store.claim({ ...input, phoneHash: 'phone-used' })).toEqual({ ok: false, reason: 'PHONE_ALREADY_USED' });
    expect(create).not.toHaveBeenCalled();
    expect(await store.claim(input)).toMatchObject({ ok: true, created: true, grant: { userId: 'seller', startedAt: startedAt.toISOString() } });
    expect(create).toHaveBeenCalledWith({ data: { ...input, startedAt, expiresAt: new Date(expiresAt) } });
  });

  it('settles a lost race from the committed row', async () => {
    let winner: ReturnType<typeof row> | null = null;
    const findUnique = vi.fn(async ({ where }: { where: { userId: string } | { phoneHash: string } }) =>
      winner && ('userId' in where ? winner.userId === where.userId : winner.phoneHash === where.phoneHash) ? winner : null);
    const create = vi.fn(async () => { throw uniqueViolation; });
    const store = createPrismaFreeWelcomeGrantRepository({ prisma: { freeWelcomeGrant: { findUnique, create } } });

    // The same account won with the same request time: its own grant.
    create.mockImplementationOnce(async () => { winner = row('phone-a', 'seller'); throw uniqueViolation; });
    expect(await store.claim(input)).toMatchObject({ ok: true, created: false, grant: { userId: 'seller' } });

    // Another account won the number: refused.
    winner = null;
    create.mockImplementationOnce(async () => { winner = row('phone-a', 'other'); throw uniqueViolation; });
    expect(await store.claim(input)).toEqual({ ok: false, reason: 'PHONE_ALREADY_USED' });
  });

  it('does not hide other database errors', async () => {
    const store = createPrismaFreeWelcomeGrantRepository({ prisma: { freeWelcomeGrant: {
      findUnique: vi.fn(async () => null), create: vi.fn(async () => { throw new Error('database down'); })
    } } });
    await expect(store.claim(input)).rejects.toThrow('database down');
  });
});
