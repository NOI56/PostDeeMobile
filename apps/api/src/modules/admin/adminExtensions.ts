// The single place admin console features are composed. A feature adds its
// routes as an AdminApiExtension; registerAdminConsole calls each one with the
// /admin/api router after rate limiting, authentication, the role check and
// the POST origin check, so every extension route is already protected.
// app.ts passes createAdminExtensions(...) (database-backed stores); the local
// preview passes memory-backed extensions of its own.
import type { PrismaClient } from '@prisma/client';
import type { RequestHandler, Response, Router } from 'express';
import type { AuthUser } from '../auth/authTypes.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import type { AdminDataSource } from './adminDataSource.js';
import { createMemoryAdminActionLog, isMemoryAdminActionLog, type AdminActionRecorder } from './adminActionLog.js';
import { createAdminCostExtension } from './adminCostRoutes.js';
import { createMemoryCostSettingsStore, createMemoryCostUsageSource, createPrismaCostSettingsStore,
  createPrismaCostUsageSource } from './adminCostStore.js';
import { emptyGrowthSnapshot } from './adminGrowth.js';
import { createAdminGrowthExtension } from './adminGrowthRoutes.js';
import { createMemoryGrowthSource, createPrismaGrowthSource } from './adminGrowthStore.js';
import { emptyHealthSnapshot } from './adminHealth.js';
import { createAdminHealthExtension } from './adminHealthRoutes.js';
import { createMemoryHealthSource, createPrismaHealthSource } from './adminHealthStore.js';
import { emptyRevenueSnapshot } from './adminRevenue.js';
import { createAdminRevenueExtension } from './adminRevenueRoutes.js';
import { createMemoryRevenueSource, createPrismaRevenueSource } from './adminRevenueStore.js';
import { createAdminNotesExtension } from './adminNotesRoutes.js';
import { createMemoryAdminNotesStore, createPrismaAdminNotesStore } from './adminNotesStore.js';
import { createAdminHistoryExtension } from './adminHistoryRoutes.js';
import { createMemoryAdminHistoryReader, createPrismaAdminHistoryReader } from './adminHistoryStore.js';
import { createAdminDirectoryExtension } from './adminDirectoryRoutes.js';
import { createMemoryDirectorySource, createPrismaDirectorySource } from './adminDirectoryStore.js';
import { createAdminCapacityExtension } from './adminCapacityRoutes.js';
import { createMemoryCapacityAlertPushStore, type CapacityAlertPushStore } from '../capacity/capacityAlertPush.js';
import type { CapacityReportReader } from '../capacity/capacityReport.js';
import { createMemoryCapacitySettingsStore, type CapacitySettingsStore } from '../capacity/capacitySettingsStore.js';
import { createMemorySalesCountsReader, createPlanSalesService, type PlanSalesService } from '../capacity/planSales.js';

export type AdminApiContext = {
  config: AdminConsoleConfig;
  now: () => Date;
  data: AdminDataSource;
  /** The verified administrator of this request. */
  actor: (res: Response) => AuthUser;
  role: (res: Response) => 'OWNER' | 'VIEWER';
  /** 403 { code: 'ADMIN_OWNER_REQUIRED' } unless the caller is an owner. */
  ownerOnly: RequestHandler;
  /** 401 { code: 'ADMIN_REAUTH_REQUIRED' } unless the sign-in is at most 15 minutes old (same rule as /trials). */
  recentSignIn: RequestHandler;
  /** Sends { code } with the AdminError's status, or 503 with fallbackCode for anything else. */
  fail: (res: Response, error: unknown, fallbackCode: string) => void;
};
export type AdminApiExtension = (api: Router, context: AdminApiContext) => void;

/** Everything a feature may need from the server; add new optional fields here, not in app.ts. */
export type AdminExtensionDeps = { prisma?: PrismaClient; now?: () => Date;
  /**
   * The one action log app.ts also gives registerAdminConsole. Without a
   * database a memory log (createMemoryAdminActionLog) is also what the notes
   * store writes to and the history page reads.
   */
  actionLog?: AdminActionRecorder;
  /**
   * Plan sales limits and capacity alerts: the settings store and the one
   * per-process sales service the member routes read (call
   * planSales.invalidate() after a save), plus the alert report when built,
   * and the team push mode store the alert monitor reads (in memory when not given).
   */
  capacity?: { settings: CapacitySettingsStore; planSales: PlanSalesService; readReport?: CapacityReportReader;
    alertPush?: CapacityAlertPushStore } };

export const createAdminExtensions = (deps: AdminExtensionDeps = {}): AdminApiExtension[] => {
  const { prisma } = deps;
  // One settings store: the revenue page reads the prices, VAT, store fee and
  // exchange rate the owner saves on the cost page.
  const settings = prisma ? createPrismaCostSettingsStore(prisma, deps.now) : createMemoryCostSettingsStore({ now: deps.now });
  const { actionLog } = deps;
  // Without a database, notes and history share a memory log (empty unless one is given).
  const memoryLog = prisma ? undefined : isMemoryAdminActionLog(actionLog) ? actionLog : createMemoryAdminActionLog({ now: deps.now });
  // Plan sales and capacity: app.ts passes the one store and sales service the member routes read. Without it
  // (local preview, no database): settings and push mode in memory, no paying members and no alert report.
  const capacity = deps.capacity ?? (() => {
    const store = createMemoryCapacitySettingsStore({ now: deps.now });
    return { settings: store, planSales: createPlanSalesService({ settings: store, readCounts: createMemorySalesCountsReader(), now: deps.now }),
      readReport: undefined, alertPush: undefined };
  })();
  const capacityAlertPush = capacity.alertPush ?? createMemoryCapacityAlertPushStore({ now: deps.now });
  const capacityLog = actionLog ?? memoryLog;
  return [
    // Cost and profit page (owner only). Without a database: starting values and no members.
    createAdminCostExtension({ settings, usage: prisma ? createPrismaCostUsageSource(prisma) : createMemoryCostUsageSource([]),
      recordAction: actionLog && (entry => actionLog.record(entry)) }),
    // Read-only report pages. Without a database each one answers for a service with no members.
    createAdminRevenueExtension({ settings,
      source: prisma ? createPrismaRevenueSource(prisma) : createMemoryRevenueSource(asOf => emptyRevenueSnapshot(asOf.toISOString())) }),
    createAdminGrowthExtension({ source: prisma ? createPrismaGrowthSource(prisma) : createMemoryGrowthSource(emptyGrowthSnapshot) }),
    createAdminHealthExtension({ source: prisma ? createPrismaHealthSource(prisma) : createMemoryHealthSource(emptyHealthSnapshot),
      readCapacityReport: capacity.readReport }),
    // Capacity and sales page: owners and viewers read, owners save (and the member sales cache is cleared at once).
    createAdminCapacityExtension({ settings: capacity.settings, planSales: capacity.planSales, readReport: capacity.readReport,
      alertPush: capacityAlertPush, recordAction: capacityLog && (entry => capacityLog.record(entry)) }),
    // Internal member notes (member drawer) and the unified action history page, owners and viewers.
    createAdminNotesExtension({ store: prisma ? createPrismaAdminNotesStore(prisma, deps.now) : createMemoryAdminNotesStore({ now: deps.now, actionLog: memoryLog }) }),
    createAdminHistoryExtension({ reader: prisma ? createPrismaAdminHistoryReader(prisma) : createMemoryAdminHistoryReader({ actionLog: memoryLog }) }),
    // Advanced member search and whole-set export. The export is written to the action log before the
    // file is sent; with no log at all it refuses. Without a database: a service with no members.
    createAdminDirectoryExtension({ source: prisma ? createPrismaDirectorySource(prisma) : createMemoryDirectorySource([]),
      recordAction: async entry => {
        const log = actionLog ?? memoryLog;
        if (!log) throw new Error('Admin action log is not configured');
        await log.record(entry);
      } })
  ];
};
