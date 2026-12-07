// Every 15 minutes, reads the capacity report and pushes the team about each
// check that reached WATCH or PROBLEM, following the repeat rule in
// capacityAlerts.ts. The last push per check is stored (AdminCapacityAlert),
// so a deploy does not repeat a push. The owner's push mode (capacityAlertPush.ts)
// limits which levels are pushed; the pages keep showing every level.
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { CapacityAlertPush } from '../notifications/supportTeamNotifier.js';
import { allowsCapacityAlertPush, defaultCapacityAlertPushMode, type CapacityAlertPushMode } from './capacityAlertPush.js';
import { shouldPushCapacityAlert } from './capacityAlerts.js';
import type { CapacityAlertStore } from './capacityAlertSource.js';
import type { CapacityReportReader } from './capacityReport.js';

const firstCheckDelayMs = 60_000;
const checkIntervalMs = 15 * 60_000;

export type CapacityAlertMonitor = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

/**
 * A push is claimed in the store before it is sent, so two API instances at
 * once (the old and the new one during a deploy) push a check once. A claimed
 * push that then fails to send is not retried before the repeat rule allows;
 * pushes are best effort anyway. Never part of readiness; a failed run is
 * reported and never throws.
 *
 * The push mode is read once per run (none given = ALL). A level the mode
 * does not allow is skipped before the claim, so it is pushed on a later run
 * once the mode allows it (and a rise to PROBLEM still pushes). When the mode
 * cannot be read the run sends nothing, since the owner may have turned
 * pushes off.
 */
export const createCapacityAlertMonitor = ({
  readReport, alertStore, notify, readPushMode, now = () => new Date(), firstRunDelayMs = firstCheckDelayMs, intervalMs = checkIntervalMs
}: {
  readReport: CapacityReportReader;
  alertStore: Pick<CapacityAlertStore, 'claim'>;
  notify: (alert: CapacityAlertPush) => Promise<void>;
  readPushMode?: () => Promise<CapacityAlertPushMode>;
  now?: () => Date; firstRunDelayMs?: number; intervalMs?: number;
}): CapacityAlertMonitor => {
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;

  const run = async () => {
    const at = now();
    let mode: CapacityAlertPushMode = defaultCapacityAlertPushMode;
    if (readPushMode) {
      try {
        mode = await readPushMode();
      } catch (error) {
        console.warn('Capacity alert check could not read the push mode', error instanceof Error ? error.name : 'unknown');
        reportMonitoringError(error, { operation: 'capacityAlerts.pushMode' });
        return;
      }
    }
    if (mode === 'OFF') return;
    let report;
    try {
      report = await readReport(at);
    } catch (error) {
      console.warn('Capacity alert check could not read the report', error instanceof Error ? error.name : 'unknown');
      reportMonitoringError(error, { operation: 'capacityAlerts.read' });
      return;
    }
    for (const check of report.checks) {
      if (check.level === 'OK' || !allowsCapacityAlertPush(mode, check.level) || !shouldPushCapacityAlert(check, at)) continue;
      try {
        const claimed = await alertStore.claim({
          checkId: check.id, level: check.level, value: check.value, sentAt: at,
          previous: check.lastSentLevel && check.lastSentAt ? { level: check.lastSentLevel, lastSentAt: check.lastSentAt } : null
        });
        if (!claimed) continue;
        const { id, kind, platform, provider, plan, value, attempts, watchAt, problemAt, level } = check;
        await notify({ id, kind, platform, provider, plan, value, attempts, watchAt, problemAt, level });
        console.info('Capacity alert pushed', { checkId: id, level });
      } catch (error) {
        console.warn('Capacity alert push failed', { checkId: check.id });
        reportMonitoringError(error, { operation: 'capacityAlerts.push' });
      }
    }
  };
  const runOnce = (): Promise<void> => {
    if (activeRun) return activeRun;
    activeRun = run().catch(() => {}).finally(() => { activeRun = undefined; });
    return activeRun;
  };
  const stop = () => {
    if (firstRun) { clearTimeout(firstRun); firstRun = undefined; }
    if (interval) { clearInterval(interval); interval = undefined; }
  };
  return {
    start: () => {
      if (interval) return;
      // Unreferenced, so these timers never keep the process alive on their own.
      firstRun = setTimeout(() => { firstRun = undefined; void runOnce(); }, firstRunDelayMs);
      firstRun.unref();
      interval = setInterval(() => { void runOnce(); }, intervalMs);
      interval.unref();
    },
    stop,
    drain: async () => { stop(); await activeRun; },
    runOnce
  };
};
