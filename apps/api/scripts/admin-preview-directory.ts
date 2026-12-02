// Local fixture only: 14 invented members for the advanced member search
// preview. No real member records; every time is relative to asOf so the
// filters keep matching on any day. Every filter value has at least one
// match and one non-match.
import { directoryPlatforms, directoryTrialStatus, type DirectoryPlan, type DirectoryPlatform, type DirectoryRow } from '../src/modules/admin/adminDirectory.js';
import type { TrialAccess } from '../src/modules/admin/trialAccess.js';

const day = 86400000;
type Fixture = { name: string; displayName: string | null; signedUpDaysAgo: number; activeDaysAgo: number | null;
  paidPlan?: DirectoryPlan; paidEndsInDays?: number | null; trial?: { plan: TrialAccess['plan']; startDaysAgo: number; days: number; revokedDaysAgo?: number };
  posts?: number; channels?: DirectoryPlatform[]; extraSets?: number; billingProblem?: boolean; notes?: number };

const fixtures: Fixture[] = [
  { name: 'mali', displayName: 'Mali S.', signedUpDaysAgo: 40, activeDaysAgo: 0, trial: { plan: 'PRO', startDaysAgo: 1, days: 7 },
    posts: 12, channels: ['TIKTOK', 'FACEBOOK_REELS'], notes: 2 },
  { name: 'narin', displayName: 'Narin P.', signedUpDaysAgo: 75, activeDaysAgo: 2, paidPlan: 'STARTER', paidEndsInDays: 18,
    posts: 28, channels: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] },
  { name: 'ploy', displayName: 'Ploy K.', signedUpDaysAgo: 118, activeDaysAgo: 1, paidPlan: 'PRO', paidEndsInDays: 25,
    posts: 43, channels: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'], notes: 1 },
  // A Starter renewal that failed: the purchased plan no longer counts.
  { name: 'anong', displayName: 'Anong W.', signedUpDaysAgo: 95, activeDaysAgo: 12, posts: 6, channels: ['INSTAGRAM_REELS'],
    billingProblem: true, notes: 1 },
  { name: 'boon', displayName: 'Boon T.', signedUpDaysAgo: 3, activeDaysAgo: 3, trial: { plan: 'STARTER', startDaysAgo: -2, days: 7 } },
  { name: 'chai', displayName: 'Chai R.', signedUpDaysAgo: 60, activeDaysAgo: 20, trial: { plan: 'BUSINESS', startDaysAgo: 20, days: 14, revokedDaysAgo: 15 },
    posts: 3, channels: ['YOUTUBE_SHORTS'] },
  { name: 'dao', displayName: 'Dao N.', signedUpDaysAgo: 50, activeDaysAgo: 0, paidPlan: 'BUSINESS', paidEndsInDays: null,
    posts: 61, channels: ['TIKTOK', 'THREADS'], extraSets: 2 },
  { name: 'ekkachai', displayName: null, signedUpDaysAgo: 8, activeDaysAgo: 6 },
  { name: 'fah', displayName: 'Fah L.', signedUpDaysAgo: 45, activeDaysAgo: 35, trial: { plan: 'PRO', startDaysAgo: 44, days: 7 }, posts: 1 },
  // Never seen after signing up long ago: inactive for 90 days by the sign-up date.
  { name: 'gun', displayName: 'Gun C.', signedUpDaysAgo: 110, activeDaysAgo: null },
  { name: 'hathai', displayName: 'Hathai M.', signedUpDaysAgo: 120, activeDaysAgo: 100, posts: 2, channels: ['FACEBOOK_REELS'] },
  // Signed up two days ago and never active yet: not inactive.
  { name: 'itt', displayName: 'Itt J.', signedUpDaysAgo: 2, activeDaysAgo: null },
  { name: 'jira', displayName: 'Jira O.', signedUpDaysAgo: 25, activeDaysAgo: 9, paidPlan: 'STARTER', paidEndsInDays: 5, posts: 9,
    channels: ['TIKTOK'], notes: 3 },
  { name: 'kanya', displayName: 'Kanya B.', signedUpDaysAgo: 15, activeDaysAgo: 0, paidPlan: 'PRO', paidEndsInDays: 12, posts: 20,
    channels: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'] }
];

export const previewDirectoryRows = (asOf: Date): DirectoryRow[] => fixtures.map((f, i) => {
  const at = (daysAgo: number) => new Date(asOf.getTime() - daysAgo * day - i * 60000).toISOString();
  const id = `fixture-${f.name}`;
  const trial: TrialAccess | null = f.trial ? { userId: id, plan: f.trial.plan, startsAt: at(f.trial.startDaysAgo),
    expiresAt: at(f.trial.startDaysAgo - f.trial.days), revokedAt: f.trial.revokedDaysAgo === undefined ? null : at(f.trial.revokedDaysAgo),
    version: f.trial.revokedDaysAgo === undefined ? 1 : 2 } : null;
  return {
    id, email: `${f.name}@example.com`, displayName: f.displayName, createdAt: at(f.signedUpDaysAgo),
    lastActiveAt: f.activeDaysAgo === null ? null : at(f.activeDaysAgo),
    paidPlan: f.paidPlan ?? 'BASIC',
    paidExpiresAt: f.paidPlan && f.paidEndsInDays != null ? at(-f.paidEndsInDays) : f.billingProblem ? at(3) : null,
    trial, trialStatus: directoryTrialStatus(trial, asOf),
    postCount: f.posts ?? 0, channelCount: (f.channels?.length ?? 0) * Math.max(1, f.extraSets ?? 1), channels: directoryPlatforms.filter(p => f.channels?.includes(p)),
    billingProblem: !!f.billingProblem, noteCount: f.notes ?? 0
  };
});
