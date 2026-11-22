import type { TrialAccess } from '../admin/trialAccess.js';

// When a member's paid access (a bought plan or an admin trial) last ended,
// as an ISO time; undefined when the member never had one. Automatic group
// cleanup reads it only for members whose plan now reads BASIC, so rule 3
// (inactive free account) never counts the paid period.
export type ReadPaidAccessEnd = (userId: string) => Promise<string | undefined>;

type SubscriptionReader = {
  findUnique: (args: {
    where: { userId: string };
    select: { plan: true; currentPeriodEnd: true; updatedAt: true };
  }) => Promise<{ plan: string; currentPeriodEnd: Date | null; updatedAt: Date } | null>;
};

/**
 * The latest of the times paid access may have ended. A paid subscription on
 * record (BASIC now, so it ended, is on hold such as PAST_DUE, or its renewal
 * webhook is late) counts its period end and its last change; a trial counts
 * its end and its revocation. Later is safer: the inactivity clock then
 * starts later, never earlier.
 */
export const createPaidAccessEndReader = ({
  subscriptions,
  trials
}: {
  subscriptions?: SubscriptionReader;
  trials?: { find: (userId: string) => Promise<TrialAccess | null> };
}): ReadPaidAccessEnd => async (userId) => {
  const times: number[] = [];
  const subscription = await subscriptions?.findUnique({
    where: { userId }, select: { plan: true, currentPeriodEnd: true, updatedAt: true }
  });
  if (subscription && subscription.plan !== 'BASIC') {
    times.push(subscription.updatedAt.getTime());
    if (subscription.currentPeriodEnd) times.push(subscription.currentPeriodEnd.getTime());
  }
  const trial = await trials?.find(userId);
  if (trial) {
    times.push(Date.parse(trial.expiresAt));
    if (trial.revokedAt) times.push(Date.parse(trial.revokedAt));
  }
  const known = times.filter(Number.isFinite);
  return known.length > 0 ? new Date(Math.max(...known)).toISOString() : undefined;
};
