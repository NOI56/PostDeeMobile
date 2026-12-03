// Shared shape of the capacity report: the alert checks the admin
// "capacity and sales" page and the health page show, and the team push
// uses. Types only; the checks are built elsewhere.
export type CapacityLevel = 'OK' | 'WATCH' | 'PROBLEM';
export type CapacityCheckKind = 'POSTS' | 'FREE_CREDITS' | 'FAILURES' | 'LIMIT_FAILURE' | 'PLAN_CAP';
export type CapacityCheck = {
  id: string;              // 'posts:YOUTUBE_SHORTS:PAID', 'posts:YOUTUBE_SHORTS:FREE', 'posts:TIKTOK', 'credits:FREE',
                           // 'failures:INSTAGRAM_REELS', 'limitFailure:THREADS', 'planCap:PRO'
  kind: CapacityCheckKind;
  platform: string | null; // Platform enum value or null
  provider: 'PAID' | 'FREE' | null;
  plan: 'STARTER' | 'PRO' | 'BUSINESS' | null;
  value: number;           // posts, credits used, failures, members — same unit as the thresholds
  attempts: number | null; // FAILURES only: published + failed in the window
  watchAt: number | null;
  problemAt: number | null;
  level: CapacityLevel;
  lastSentLevel: 'WATCH' | 'PROBLEM' | null;
  lastSentAt: string | null;
};
export type CapacityReport = { checkedAt: string; windowHours: 24; checks: CapacityCheck[] };
export type CapacityReportReader = (now: Date) => Promise<CapacityReport>;
