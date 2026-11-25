import type { RequestHandler } from 'express';

import type { AppCheckMode } from '../../config/env.js';
import { reportMonitoringError, type MonitoringContext } from '../../monitoring/sentryMonitoring.js';
import { readAuthUser } from '../auth/authTypes.js';
import type { AppCheckVerification, AppCheckVerifier } from './appCheckVerifier.js';

// Express lowercases header names; the app sends X-Firebase-AppCheck.
export const appCheckHeaderName = 'x-firebase-appcheck';

export type AppCheckOutcome = 'valid' | 'missing' | 'invalid' | 'unavailable';

// What a trace line may carry. Never the token itself.
export type AppCheckTrace = {
  mode: Exclude<AppCheckMode, 'off'>;
  outcome: AppCheckOutcome;
  reason?: string;
  // Firebase app id of a verified token (public, like the package name).
  appId?: string;
  // android, ios or web, read from the app id. The app sends no platform or
  // version header, so a missing or invalid token has neither.
  platform?: string;
  accountId?: string;
};

export type AppCheckCounts = Record<AppCheckOutcome, number>;

export type AppCheckOutcomeRecorder = {
  record: (trace: AppCheckTrace) => void;
  // Totals since this process started, for a later admin view.
  readCounts: () => AppCheckCounts & { since: string };
};

const hourMs = 60 * 60 * 1000;
const emptyCounts = (): AppCheckCounts => ({ valid: 0, missing: 0, invalid: 0, unavailable: 0 });

// Counts every outcome in memory. Logs only the first few of each outcome per
// hour, plus one summary line per hour, so busy traffic cannot flood the log.
export const createAppCheckOutcomeRecorder = ({
  samplesPerOutcomePerHour = 20,
  logTrace = (trace: AppCheckTrace) => console.info('App Check trace', JSON.stringify(trace)),
  logSummary = (summary: Record<string, unknown>) => console.info('App Check summary', JSON.stringify(summary)),
  now = Date.now
}: {
  samplesPerOutcomePerHour?: number;
  logTrace?: (trace: AppCheckTrace) => void;
  logSummary?: (summary: Record<string, unknown>) => void;
  now?: () => number;
} = {}): AppCheckOutcomeRecorder => {
  const startedAt = now();
  const totals = emptyCounts();
  let windowStartedAt = startedAt;
  let windowCounts = emptyCounts();

  return {
    record: (trace) => {
      const time = now();

      if (time - windowStartedAt >= hourMs) {
        logSummary({
          windowStartedAt: new Date(windowStartedAt).toISOString(),
          windowEndedAt: new Date(time).toISOString(),
          ...windowCounts
        });
        windowStartedAt = time;
        windowCounts = emptyCounts();
      }

      totals[trace.outcome] += 1;
      windowCounts[trace.outcome] += 1;

      if (windowCounts[trace.outcome] <= samplesPerOutcomePerHour) {
        logTrace(trace);
      }
    },
    readCounts: () => ({ since: new Date(startedAt).toISOString(), ...totals })
  };
};

const readAppCheckToken = (value: string | string[] | undefined) => {
  const header = (Array.isArray(value) ? value[0] : value)?.trim();
  return header ? header : undefined;
};

const readPlatform = (appId: string | undefined) => {
  const platform = appId?.split(':')[2];
  return platform === 'android' || platform === 'ios' || platform === 'web' ? platform : undefined;
};

const toTrace = (
  mode: AppCheckTrace['mode'],
  verification: AppCheckVerification | { status: 'missing' },
  accountId: string | undefined
): AppCheckTrace => {
  const appId = 'appId' in verification ? verification.appId : undefined;
  const platform = readPlatform(appId);

  return {
    mode,
    outcome: verification.status,
    ...('reason' in verification ? { reason: verification.reason } : {}),
    ...(appId ? { appId } : {}),
    ...(platform ? { platform } : {}),
    ...(accountId ? { accountId } : {})
  };
};

export const appNotVerifiedResponse = {
  status: 'error',
  code: 'APP_NOT_VERIFIED',
  message: 'This app could not be verified.'
} as const;

// Runs after the sign-in check (so the account is known) and before the
// account rate limit. monitor never refuses; enforce answers 403 to a missing
// or invalid token. When verification cannot run (a Firebase outage) both
// modes let the request through, and enforce reports it to error monitoring.
export const createAppCheckMiddleware = ({
  mode,
  verifier,
  recorder,
  report = reportMonitoringError,
  reportIntervalMs = 60_000,
  now = Date.now
}: {
  mode: AppCheckMode;
  verifier: AppCheckVerifier;
  recorder: AppCheckOutcomeRecorder;
  report?: (error: unknown, context: MonitoringContext) => void;
  // At most one outage report per interval.
  reportIntervalMs?: number;
  now?: () => number;
}): RequestHandler => {
  if (mode === 'off') {
    return (_request, _response, next) => next();
  }

  let lastReportedAt: number | undefined;

  return async (request, response, next) => {
    const token = readAppCheckToken(request.headers[appCheckHeaderName]);
    const verification: AppCheckVerification | { status: 'missing' } = token === undefined
      ? { status: 'missing' }
      : await Promise.resolve()
        .then(() => verifier.verify(token))
        .catch((): AppCheckVerification => ({ status: 'unavailable', reason: 'error' }));

    try {
      recorder.record(toTrace(mode, verification, readAuthUser(response.locals)?.id));
    } catch {
      // Recording must never change the answer.
    }

    if (mode === 'enforce') {
      if (verification.status === 'missing' || verification.status === 'invalid') {
        response.status(403).json(appNotVerifiedResponse);
        return;
      }

      if (verification.status === 'unavailable') {
        const time = now();
        if (lastReportedAt === undefined || time - lastReportedAt >= reportIntervalMs) {
          lastReportedAt = time;
          try {
            report(new Error(`App Check verification unavailable (${verification.reason})`), {
              operation: 'appcheck.unavailable',
              method: request.method
            });
          } catch {
            // Reporting must never change the answer either.
          }
        }
      }
    }

    next();
  };
};
