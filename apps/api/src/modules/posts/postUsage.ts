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

export const countCurrentMonthPostUnits = (posts: PostUsageInput[], now = new Date()) =>
  posts
    .filter((post) => isCurrentMonthPost(post, now))
    .reduce((total, post) => total + Math.max(
      (post.platforms?.length ?? 1) - (post.addonPostUnits ?? 0) - countRefundedUnits(post), 0), 0);

export const readUtcMonthBounds = (now: Date) => ({
  start: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)),
  end: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1))
});
