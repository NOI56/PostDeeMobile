import type { RequestHandler } from 'express';

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { readAuthUser } from '../auth/authTypes.js';

/**
 * Records `User.lastActiveAt` at most once per UTC day per account (used by a
 * later "inactive accounts" rule). The write starts after the response has
 * finished, so it never slows or fails a request, and by then a first request
 * has already created the user row. A bounded in-process cache skips accounts
 * already recorded today; the store's conditional write covers other replicas
 * and restarts.
 */
export const createUserActivityTracker = ({
  recordActivity,
  isOwnerActive = () => true,
  now = () => new Date(),
  maxCachedUsers = 50_000,
  reportError = reportMonitoringError
}: {
  recordActivity: (userId: string, at: Date) => Promise<boolean>;
  // False while this process deletes the account, so no write races it.
  isOwnerActive?: (userId: string) => boolean;
  now?: () => Date;
  maxCachedUsers?: number;
  reportError?: typeof reportMonitoringError;
}) => {
  const recordedDayByUser = new Map<string, string>();

  const record = async (userId: string): Promise<void> => {
    const at = now();
    const day = at.toISOString().slice(0, 10);
    if (recordedDayByUser.get(userId) === day || !isOwnerActive(userId)) return;
    if (recordedDayByUser.size >= maxCachedUsers) recordedDayByUser.clear();
    // Claimed before the write so concurrent requests write once.
    recordedDayByUser.set(userId, day);
    try {
      await recordActivity(userId, at);
    } catch (error) {
      if (recordedDayByUser.get(userId) === day) recordedDayByUser.delete(userId);
      reportError(error, { operation: 'users.activity' });
    }
  };

  const middleware: RequestHandler = (_request, response, next) => {
    const authUser = readAuthUser(response.locals);
    if (authUser) {
      response.once('finish', () => {
        void record(authUser.id).catch(() => undefined);
      });
    }
    next();
  };

  return { record, middleware };
};
