// The admin action log: one row per admin console action that has no table of
// its own (store page takedowns, service notice changes, cost settings saves,
// the Dot switch, member notes, member exports and capacity settings saves). Trial changes and operator
// account deletions keep their own audit tables; the history page merges all
// three. Rows about a member are removed with the account (cascade).
import { randomUUID } from 'node:crypto';
import { Prisma, type PrismaClient } from '@prisma/client';

export const adminActionKinds = ['STORE_PAGE_UNPUBLISH', 'INCIDENT_CREATE', 'INCIDENT_UPDATE', 'INCIDENT_RESOLVE',
  'COST_SETTINGS_SAVE', 'SUPPORT_BOT_SWITCH', 'MEMBER_NOTE_ADD', 'MEMBER_NOTE_DELETE', 'MEMBER_EXPORT', 'CAPACITY_SETTINGS_SAVE'] as const;
export type AdminActionKind = typeof adminActionKinds[number];
export type AdminActionEntry = {
  /** Deterministic id for an action that may be replayed; a duplicate id is ignored. */
  id?: string;
  actorId: string; kind: AdminActionKind; targetUserId?: string | null;
  /** JSON-safe and small; never note text, money amounts or exported rows. */
  detail: Record<string, unknown>;
};
export type AdminActionRecorder = { record(entry: AdminActionEntry): Promise<void> };
export type AdminActionLogRow = { id: string; actorId: string; kind: string; targetUserId: string | null;
  detail: Record<string, unknown>; createdAt: string };
export type MemoryAdminActionLog = AdminActionRecorder & {
  /** Every stored row in insertion order (copies). */
  rows: () => AdminActionLogRow[];
  /** Synchronous write used by memory stores that must log atomically with their own change. Returns false for a duplicate id. */
  append: (entry: AdminActionEntry) => boolean;
};

export const adminActionDetailLimit = 2000;
/** Validates an entry and returns the row to store; throws for an unknown kind or a detail that is not a small object. */
export const adminActionRow = (entry: AdminActionEntry, createdAt: Date) => {
  if (!adminActionKinds.includes(entry.kind)) throw new Error('Unknown admin action kind');
  const { detail } = entry;
  if (!detail || typeof detail !== 'object' || Array.isArray(detail)) throw new Error('Admin action detail must be an object');
  const json = JSON.stringify(detail);
  if (json.length > adminActionDetailLimit) throw new Error('Admin action detail is too large');
  if (typeof entry.actorId !== 'string' || !entry.actorId) throw new Error('Admin action needs an actor');
  return { id: entry.id ?? randomUUID(), actorId: entry.actorId, kind: entry.kind, targetUserId: entry.targetUserId ?? null,
    detail: JSON.parse(json) as Record<string, unknown>, createdAt };
};

export const createMemoryAdminActionLog = ({ now = () => new Date() }: { now?: () => Date } = {}): MemoryAdminActionLog => {
  const stored = new Map<string, AdminActionLogRow>();
  const append = (entry: AdminActionEntry) => {
    const row = adminActionRow(entry, now());
    if (stored.has(row.id)) return false;
    stored.set(row.id, { ...row, createdAt: row.createdAt.toISOString() });
    return true;
  };
  return {
    record: async entry => { append(entry); },
    append,
    rows: () => structuredClone([...stored.values()])
  };
};
export const isMemoryAdminActionLog = (log: AdminActionRecorder | undefined): log is MemoryAdminActionLog =>
  !!log && typeof (log as Partial<MemoryAdminActionLog>).rows === 'function' && typeof (log as Partial<MemoryAdminActionLog>).append === 'function';

/** Writes one validated row with the given client (a transaction client inside a store's transaction). */
export const writeAdminActionRow = (client: Pick<Prisma.TransactionClient, 'adminActionLog'>, entry: AdminActionEntry, createdAt: Date) => {
  const row = adminActionRow(entry, createdAt);
  return client.adminActionLog.createMany({ skipDuplicates: true,
    data: [{ ...row, detail: row.detail as Prisma.InputJsonValue }] });
};

export const createPrismaAdminActionLog = (prisma: Pick<PrismaClient, 'adminActionLog'>,
  now: () => Date = () => new Date()): AdminActionRecorder => ({
  record: async entry => {
    try {
      await writeAdminActionRow(prisma, entry, now());
    } catch (error) {
      // The member was deleted meanwhile: their rows would be removed with the account anyway.
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2003') return;
      throw error;
    }
  }
});

/** Best-effort write for an action that already succeeded: a failure is reported, never thrown. */
export const recordAdminActionSafely = async (record: ((entry: AdminActionEntry) => Promise<void>) | undefined, entry: AdminActionEntry) => {
  if (!record) return;
  try {
    await record(entry);
  } catch (error) {
    console.error('Admin action log write failed', JSON.stringify({ kind: entry.kind, actorId: entry.actorId,
      error: error instanceof Error ? error.message : 'unknown' }));
  }
};
