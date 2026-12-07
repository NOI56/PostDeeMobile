import type { PlatformPublishStore, RecordedPlatformPublish } from '../modules/platformPublishes/platformPublishStore.js';
import type { PostStore } from '../modules/posts/postStore.js';

// The post status once every platform has a final result: all published,
// some published, or none; publishedAt is the latest platform publish time.
// Shared with PostProxy result webhooks.
export const aggregateFinalPlatformResults = (
  results: Array<Pick<RecordedPlatformPublish, 'status' | 'publishedAt'>>
): { status: 'PUBLISHED' | 'PARTIAL_PUBLISHED' | 'FAILED'; publishedAt?: string } => {
  const published = results.filter((record) => record.status === 'PUBLISHED');
  const status = published.length === results.length ? 'PUBLISHED'
    : published.length > 0 ? 'PARTIAL_PUBLISHED' : 'FAILED';
  const publishedAt = published.flatMap((record) => record.publishedAt ? [record.publishedAt] : []).sort().at(-1);
  return { status, ...(publishedAt ? { publishedAt } : {}) };
};

// A saved terminal receipt: FAILED, or PUBLISHED with a provider or platform
// reference, its delivery outcome and a valid publish time. Anything else is
// never taken as final.
export const isFinalPlatformRecord = (record: RecordedPlatformPublish | undefined): boolean =>
  Boolean(record && (
    record.status === 'FAILED' || (record.status === 'PUBLISHED' &&
      (record.providerPostId || record.externalPostId) && record.deliveryOutcome &&
      record.publishedAt && Number.isFinite(Date.parse(record.publishedAt)))
  ));

// A platform the in-process result check finishes by itself: one waiting
// for the provider's result (PUBLISHING with its post id), or one with no
// provider id and no result at all (the publish was interrupted; it ends as
// an unknown outcome once the post has waited long enough). See
// workers/inProcessPublishResults.ts.
export const isPlatformResultCheckedInBackground = (record: RecordedPlatformPublish | undefined) =>
  !record || record.status === 'PUBLISHING';

// Run only before the single-process scheduler starts claiming work. Recovery
// uses saved terminal receipts; it never calls a provider or requeues a post.
// `resultsCheckedInBackground` (the scheduler runs the in-process result
// check): a post whose unfinished platforms the check finishes by itself is
// left to it and does not need an operator.
export const reconcileInterruptedPublishes = async ({
  postStore, platformPublishStore, resultsCheckedInBackground = false
}: { postStore: PostStore; platformPublishStore: PlatformPublishStore; resultsCheckedInBackground?: boolean }) => {
  const posts = await postStore.listPublishing();
  let recovered = 0;
  let requiresReconciliation = 0;
  for (let offset = 0; offset < posts.length; offset += 100) {
    const batch = posts.slice(offset, offset + 100);
    const records = await platformPublishStore.listForPostIds?.(batch.map((post) => post.id)) ?? [];
    for (const post of batch) {
      const platforms = [...new Set(post.platforms)];
      const results = platforms.map((platform) => records.find((record) => record.postId === post.id && record.platform === platform));
      const complete = results.length > 0 && results.every(isFinalPlatformRecord);
      if (!complete) {
        const checkedInBackground = resultsCheckedInBackground && results.length > 0 &&
          results.every((record) => isFinalPlatformRecord(record) || isPlatformResultCheckedInBackground(record));
        if (!checkedInBackground) requiresReconciliation += 1;
        continue;
      }
      const { status, publishedAt } = aggregateFinalPlatformResults(results as RecordedPlatformPublish[]);
      if (await postStore.finalizeInterruptedPublish({
        postId: post.id, status, ...(publishedAt ? { publishedAt } : {})
      })) {
        recovered += 1;
      }
    }
  }
  return { recovered, requiresReconciliation };
};
