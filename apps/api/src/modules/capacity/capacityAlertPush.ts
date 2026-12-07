// Which capacity alert levels go to the team's phones (owner setting on the
// admin "capacity and sales" page): ALL (WATCH and PROBLEM, the default),
// PROBLEM_ONLY or OFF. It changes only the push; the capacity page and the
// health page keep showing every level.
//
// Stored as its own row of AdminCapacitySetting (id "alertPush", settings
// { mode }), never as a key of the "global" row: readCapacitySettings is
// strict about keys, so if the API were rolled back to code without this
// setting, a "global" row with an extra key would stop validating and read as
// the defaults (every plan open for sale). Older code never reads this row.
// Last write wins (no expectedVersion); version only counts the saves.
import type { Prisma, PrismaClient } from '@prisma/client';
import { AdminError } from '../admin/trialAccess.js';
import type { CapacityAlertLevel } from './capacityAlerts.js';

export const capacityAlertPushModes = ['ALL', 'PROBLEM_ONLY', 'OFF'] as const;
export type CapacityAlertPushMode = typeof capacityAlertPushModes[number];
export const defaultCapacityAlertPushMode: CapacityAlertPushMode = 'ALL';
export type CapacityAlertPushSetting = { mode: CapacityAlertPushMode };

/** Strict validation of { mode }; anything else, unknown keys included, is ADMIN_CAPACITY_INVALID. */
export const readCapacityAlertPushSetting = (value: unknown): CapacityAlertPushSetting => {
  const invalid = () => new AdminError('ADMIN_CAPACITY_INVALID', 400);
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.getPrototypeOf(value) !== Object.prototype) throw invalid();
  const keys = Object.keys(value);
  const mode = (value as Record<string, unknown>).mode;
  if (keys.length !== 1 || keys[0] !== 'mode' || !capacityAlertPushModes.includes(mode as CapacityAlertPushMode)) throw invalid();
  return { mode: mode as CapacityAlertPushMode };
};

/** Whether a check at this level is pushed under the mode. */
export const allowsCapacityAlertPush = (mode: CapacityAlertPushMode, level: CapacityAlertLevel): boolean =>
  mode === 'ALL' || (mode === 'PROBLEM_ONLY' && level === 'PROBLEM');

export type CapacityAlertPushState = { mode: CapacityAlertPushMode; saved: boolean; version: number; updatedAt: string | null };
export type CapacityAlertPushStore = {
  read: () => Promise<CapacityAlertPushState>;
  /** A mode that does not validate is ADMIN_CAPACITY_INVALID and nothing is written. */
  save: (input: { mode: CapacityAlertPushMode; actorId: string }) => Promise<CapacityAlertPushState>;
};
type StoredRow = { settings: unknown; version: number; updatedAt: Date };

const rowId = 'alertPush';
// No row, or a stored row that does not validate, reads as ALL with saved: false.
export const readStoredCapacityAlertPush = (row: StoredRow | null): CapacityAlertPushState => {
  if (!row) return { mode: defaultCapacityAlertPushMode, saved: false, version: 0, updatedAt: null };
  try {
    return { mode: readCapacityAlertPushSetting(row.settings).mode, saved: true, version: row.version, updatedAt: row.updatedAt.toISOString() };
  } catch {
    return { mode: defaultCapacityAlertPushMode, saved: false, version: row.version, updatedAt: null };
  }
};

export const createMemoryCapacityAlertPushStore = ({ now = () => new Date(), initial = null }:
  { now?: () => Date; initial?: (StoredRow & { updatedBy: string }) | null } = {}): CapacityAlertPushStore => {
  let row: (StoredRow & { updatedBy: string }) | null = initial ? structuredClone(initial) : null;
  return {
    read: async () => readStoredCapacityAlertPush(row ? structuredClone(row) : null),
    save: async ({ mode, actorId }) => {
      const valid = readCapacityAlertPushSetting({ mode });
      row = { settings: valid, version: (row?.version ?? 0) + 1, updatedBy: actorId, updatedAt: now() };
      return readStoredCapacityAlertPush(structuredClone(row));
    }
  };
};

// One upsert: the first save inserts version 1, later saves add one in the same statement.
export const createPrismaCapacityAlertPushStore = (prisma: Pick<PrismaClient, 'adminCapacitySetting'>,
  now: () => Date = () => new Date()): CapacityAlertPushStore => ({
  read: async () => readStoredCapacityAlertPush(await prisma.adminCapacitySetting.findUnique({ where: { id: rowId } })),
  save: async ({ mode, actorId }) => {
    const settings = readCapacityAlertPushSetting({ mode }) as unknown as Prisma.InputJsonValue;
    const updatedAt = now();
    const row = await prisma.adminCapacitySetting.upsert({ where: { id: rowId },
      create: { id: rowId, settings, version: 1, updatedBy: actorId, updatedAt },
      update: { settings, version: { increment: 1 }, updatedBy: actorId, updatedAt } });
    return readStoredCapacityAlertPush(row);
  }
});
