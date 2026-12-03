import { Prisma, type PrismaClient } from '@prisma/client';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { adminActionKinds, createMemoryAdminActionLog, createPrismaAdminActionLog, isMemoryAdminActionLog,
  recordAdminActionSafely } from './adminActionLog.js';

const now = () => new Date('2026-12-03T08:00:00.000Z');
const knownError = (code: string) => new Prisma.PrismaClientKnownRequestError(`fixture ${code}`, { code, clientVersion: 'fixture' });
afterEach(() => { vi.restoreAllMocks(); });

describe('admin action log (memory)', () => {
  it('lists the kinds of the shared contract', () => {
    expect(adminActionKinds).toEqual(['STORE_PAGE_UNPUBLISH', 'INCIDENT_CREATE', 'INCIDENT_UPDATE', 'INCIDENT_RESOLVE',
      'COST_SETTINGS_SAVE', 'SUPPORT_BOT_SWITCH', 'MEMBER_NOTE_ADD', 'MEMBER_NOTE_DELETE', 'MEMBER_EXPORT', 'CAPACITY_SETTINGS_SAVE']);
  });
  it('writes one row stamped now, with a random id when none is given', async () => {
    const log = createMemoryAdminActionLog({ now });
    await log.record({ actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: true } });
    await log.record({ actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: false } });
    const rows = log.rows();
    expect(rows).toHaveLength(2);
    expect(rows[0]).toEqual({ id: expect.stringMatching(/^[0-9a-f-]{36}$/), actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH',
      targetUserId: null, detail: { enabled: true }, createdAt: '2026-12-03T08:00:00.000Z' });
    expect(rows[0].id).not.toBe(rows[1].id);
    expect(isMemoryAdminActionLog(log)).toBe(true);
    expect(isMemoryAdminActionLog({ record: async () => undefined })).toBe(false);
  });
  it('ignores a repeated id and keeps the first row', async () => {
    const log = createMemoryAdminActionLog({ now });
    await log.record({ id: 'cost-settings:v2', actorId: 'owner', kind: 'COST_SETTINGS_SAVE', detail: { version: 2 } });
    await log.record({ id: 'cost-settings:v2', actorId: 'other', kind: 'COST_SETTINGS_SAVE', detail: { version: 9 } });
    expect(log.rows()).toEqual([expect.objectContaining({ id: 'cost-settings:v2', actorId: 'owner', detail: { version: 2 } })]);
  });
  it('rejects a detail over 2,000 JSON characters, a non-object detail and an unknown kind', async () => {
    const log = createMemoryAdminActionLog({ now });
    await expect(log.record({ actorId: 'owner', kind: 'MEMBER_EXPORT', detail: { filters: 'x'.repeat(2000) } })).rejects.toThrow();
    await expect(log.record({ actorId: 'owner', kind: 'MEMBER_EXPORT', detail: [] as unknown as Record<string, unknown> })).rejects.toThrow();
    await expect(log.record({ actorId: 'owner', kind: 'NOPE' as never, detail: {} })).rejects.toThrow();
    // Exactly 2,000 characters is allowed.
    const fill = 'y'.repeat(2000 - JSON.stringify({ f: '' }).length);
    await log.record({ actorId: 'owner', kind: 'MEMBER_EXPORT', detail: { f: fill } });
    expect(log.rows()).toHaveLength(1);
  });
  it('hands out copies, so callers cannot change stored rows', async () => {
    const log = createMemoryAdminActionLog({ now });
    const detail = { slug: 'tea-shop', reason: 'scam' };
    await log.record({ actorId: 'owner', kind: 'STORE_PAGE_UNPUBLISH', targetUserId: 'member', detail });
    detail.slug = 'changed';
    log.rows()[0].detail.slug = 'changed too';
    expect(log.rows()[0]).toMatchObject({ targetUserId: 'member', detail: { slug: 'tea-shop' } });
  });
});

describe('admin action log (Prisma)', () => {
  const fake = (createMany: (args: unknown) => Promise<unknown>) =>
    ({ adminActionLog: { createMany: vi.fn(createMany) } }) as unknown as PrismaClient & { adminActionLog: { createMany: ReturnType<typeof vi.fn> } };
  it('inserts with skipDuplicates and the time of the write', async () => {
    const prisma = fake(async () => ({ count: 1 }));
    await createPrismaAdminActionLog(prisma, now).record({ id: 'note-add:abc', actorId: 'viewer', kind: 'MEMBER_NOTE_ADD',
      targetUserId: 'member', detail: { noteId: 'abc' } });
    expect(prisma.adminActionLog.createMany).toHaveBeenCalledWith({ skipDuplicates: true, data: [{ id: 'note-add:abc', actorId: 'viewer',
      kind: 'MEMBER_NOTE_ADD', targetUserId: 'member', detail: { noteId: 'abc' }, createdAt: now() }] });
  });
  it('makes a random id when none is given', async () => {
    const prisma = fake(async () => ({ count: 1 }));
    await createPrismaAdminActionLog(prisma, now).record({ actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: true } });
    const args = prisma.adminActionLog.createMany.mock.calls[0][0] as { data: { id: string; targetUserId: string | null }[] };
    expect(args.data[0].id).toMatch(/^[0-9a-f-]{36}$/);
    expect(args.data[0].targetUserId).toBeNull();
  });
  it('skips a row whose member is gone but passes any other failure on', async () => {
    await expect(createPrismaAdminActionLog(fake(async () => { throw knownError('P2003'); }), now)
      .record({ actorId: 'owner', kind: 'STORE_PAGE_UNPUBLISH', targetUserId: 'gone', detail: { slug: 'a-b', reason: 'abc' } })).resolves.toBeUndefined();
    await expect(createPrismaAdminActionLog(fake(async () => { throw new Error('database down'); }), now)
      .record({ actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: true } })).rejects.toThrow('database down');
  });
  it('validates before writing', async () => {
    const prisma = fake(async () => ({ count: 1 }));
    await expect(createPrismaAdminActionLog(prisma, now).record({ actorId: 'owner', kind: 'MEMBER_EXPORT',
      detail: { filters: 'x'.repeat(2001) } })).rejects.toThrow();
    expect(prisma.adminActionLog.createMany).not.toHaveBeenCalled();
  });
});

describe('recordAdminActionSafely', () => {
  it('records through the given function', async () => {
    const record = vi.fn(async () => undefined);
    await recordAdminActionSafely(record, { actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: true } });
    expect(record).toHaveBeenCalledWith({ actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: true } });
    await expect(recordAdminActionSafely(undefined, { actorId: 'owner', kind: 'SUPPORT_BOT_SWITCH', detail: {} })).resolves.toBeUndefined();
  });
  it('reports a failed write and never throws', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    await expect(recordAdminActionSafely(async () => { throw new Error('log down'); },
      { actorId: 'owner', kind: 'COST_SETTINGS_SAVE', detail: { version: 3 } })).resolves.toBeUndefined();
    expect(error).toHaveBeenCalledWith('Admin action log write failed', expect.stringContaining('COST_SETTINGS_SAVE'));
  });
});
