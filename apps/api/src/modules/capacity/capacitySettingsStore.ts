// Storage for the plan sales switches and capacity alert levels: one row,
// id "global", with an optimistic version (same rules as the cost settings
// in admin/adminCostStore.ts).
import { Prisma, type PrismaClient } from '@prisma/client';
import { AdminError } from '../admin/trialAccess.js';
import { cloneCapacitySettings, defaultCapacitySettings, readCapacitySettings, type CapacitySettings } from './capacitySettings.js';

export type CapacitySettingsState = { settings: CapacitySettings; saved: boolean; version: number; updatedAt: string | null };
export type CapacitySettingsStore = {
  read: () => Promise<CapacitySettingsState>;
  /**
   * expectedVersion must equal the stored version (0 when nothing is stored),
   * else ADMIN_CAPACITY_CHANGED. Settings that do not validate are
   * ADMIN_CAPACITY_INVALID and nothing is written.
   */
  save: (input: { expectedVersion: number; settings: CapacitySettings; actorId: string }) => Promise<CapacitySettingsState>;
};
type StoredRow = { settings: unknown; version: number; updatedAt: Date };

const settingsId = 'global';
const changed = () => new AdminError('ADMIN_CAPACITY_CHANGED', 409);
// No row, or a stored row that no longer validates, reads as the defaults
// (every plan open) with saved: false; a bad row keeps its version so the
// next save can replace it.
export const readStoredCapacitySettings = (row: StoredRow | null): CapacitySettingsState => {
  if (!row) return { settings: cloneCapacitySettings(defaultCapacitySettings), saved: false, version: 0, updatedAt: null };
  try {
    return { settings: readCapacitySettings(row.settings), saved: true, version: row.version, updatedAt: row.updatedAt.toISOString() };
  } catch {
    return { settings: cloneCapacitySettings(defaultCapacitySettings), saved: false, version: row.version, updatedAt: null };
  }
};

export const createMemoryCapacitySettingsStore = ({ now = () => new Date(), initial = null }:
  { now?: () => Date; initial?: (StoredRow & { updatedBy: string }) | null } = {}): CapacitySettingsStore => {
  let row: (StoredRow & { updatedBy: string }) | null = initial ? structuredClone(initial) : null;
  return {
    read: async () => readStoredCapacitySettings(row ? structuredClone(row) : null),
    save: async ({ expectedVersion, settings, actorId }) => {
      const valid = readCapacitySettings(settings);
      if ((row?.version ?? 0) !== expectedVersion) throw changed();
      row = { settings: valid, version: expectedVersion + 1, updatedBy: actorId, updatedAt: now() };
      return readStoredCapacitySettings(structuredClone(row));
    }
  };
};

// Each save is one atomic statement, so two concurrent saves with the same
// expectedVersion cannot both win: the first write is an INSERT that the
// primary key lets only one caller complete (the other gets P2002), and
// later writes are UPDATE ... WHERE version = expectedVersion, which
// PostgreSQL re-checks after waiting for the other writer's row lock, so the
// loser updates 0 rows. Both losers answer ADMIN_CAPACITY_CHANGED.
export const createPrismaCapacitySettingsStore = (prisma: Pick<PrismaClient, 'adminCapacitySetting'>,
  now: () => Date = () => new Date()): CapacitySettingsStore => ({
  read: async () => readStoredCapacitySettings(await prisma.adminCapacitySetting.findUnique({ where: { id: settingsId } })),
  save: async ({ expectedVersion, settings, actorId }) => {
    const valid = readCapacitySettings(settings);
    const data = { settings: valid as unknown as Prisma.InputJsonValue, version: expectedVersion + 1, updatedBy: actorId, updatedAt: now() };
    if (expectedVersion === 0) {
      try {
        await prisma.adminCapacitySetting.create({ data: { id: settingsId, ...data } });
      } catch (error) {
        if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') throw changed();
        throw error;
      }
    } else {
      const { count } = await prisma.adminCapacitySetting.updateMany({ where: { id: settingsId, version: expectedVersion }, data });
      if (count !== 1) throw changed();
    }
    return readStoredCapacitySettings({ settings: valid, version: data.version, updatedAt: data.updatedAt });
  }
});
