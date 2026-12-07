export type PostUsageInput = {
  createdAt: string;
  platforms?: unknown[];
  addonPostUnits?: number;
  // Platforms whose unit was returned because the post never reached them
  // (PostProxy publishing). Add-on units are returned first, so these come
  // off the monthly allowance only once addonPostUnits is already lowered.
  refundedPlatforms?: unknown[];
};

const countRefundedUnits = (post: PostUsageInput) =>
  post.refundedPlatforms?.filter((platform) => post.platforms?.includes(platform) ?? true).length ?? 0;

export const isCurrentMonthPost = (post: PostUsageInput, now = new Date()) => {
  const createdAt = new Date(post.createdAt);

  return (
    !Number.isNaN(createdAt.valueOf()) &&
    createdAt.getUTCFullYear() === now.getUTCFullYear() &&
    createdAt.getUTCMonth() === now.getUTCMonth()
  );
};

export const countCurrentMonthPosts = (posts: PostUsageInput[], now = new Date()) =>
  posts.filter((post) => isCurrentMonthPost(post, now)).length;

const countPostUnits = (posts: PostUsageInput[]) => posts.reduce((total, post) => total + Math.max(
  (post.platforms?.length ?? 1) - (post.addonPostUnits ?? 0) - countRefundedUnits(post), 0), 0);

export const countCurrentMonthPostUnits = (posts: PostUsageInput[], now = new Date()) =>
  countPostUnits(posts.filter((post) => isCurrentMonthPost(post, now)));

// A fixed allowance window instead of the calendar month: Basic's welcome
// grant counts posts created in [start, end), across month boundaries.
export type PostQuotaWindow = { start: string; end: string };

export const isPostInQuotaWindow = (post: Pick<PostUsageInput, 'createdAt'>, window: PostQuotaWindow) => {
  const createdAt = Date.parse(post.createdAt);
  return !Number.isNaN(createdAt) && createdAt >= Date.parse(window.start) && createdAt < Date.parse(window.end);
};

export const countQuotaWindowPostUnits = (posts: PostUsageInput[], window: PostQuotaWindow) =>
  countPostUnits(posts.filter((post) => isPostInQuotaWindow(post, window)));

// Allowance units already used at `now`: inside the window when one is given,
// else in the current UTC month.
export const countAllowancePostUnits = (posts: PostUsageInput[], now: Date, window?: PostQuotaWindow) =>
  window ? countQuotaWindowPostUnits(posts, window) : countCurrentMonthPostUnits(posts, now);

// A window allowance applies only inside its window; outside it nothing is left.
export const readWindowedPostUnitLimit = (limit: number | null, now: string, window?: PostQuotaWindow) =>
  window && limit !== null && !isPostInQuotaWindow({ createdAt: now }, window) ? 0 : limit;

export const readUtcMonthBounds = (now: Date) => ({
  start: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)),
  end: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1))
});
