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
export type AdminExtensionDeps = { prisma?: PrismaClient; now?: () => Date };

export const createAdminExtensions = (deps: AdminExtensionDeps = {}): AdminApiExtension[] => {
  const { prisma } = deps;
  // One settings store: the revenue page reads the prices, VAT, store fee and
  // exchange rate the owner saves on the cost page.
  const settings = prisma ? createPrismaCostSettingsStore(prisma, deps.now) : createMemoryCostSettingsStore({ now: deps.now });
  return [
    // Cost and profit page (owner only). Without a database: starting values and no members.
    createAdminCostExtension({ settings, usage: prisma ? createPrismaCostUsageSource(prisma) : createMemoryCostUsageSource([]) }),
    // Read-only report pages. Without a database each one answers for a service with no members.
    createAdminRevenueExtension({ settings,
      source: prisma ? createPrismaRevenueSource(prisma) : createMemoryRevenueSource(asOf => emptyRevenueSnapshot(asOf.toISOString())) }),
    createAdminGrowthExtension({ source: prisma ? createPrismaGrowthSource(prisma) : createMemoryGrowthSource(emptyGrowthSnapshot) }),
    createAdminHealthExtension({ source: prisma ? createPrismaHealthSource(prisma) : createMemoryHealthSource(emptyHealthSnapshot) })
  ];
};
