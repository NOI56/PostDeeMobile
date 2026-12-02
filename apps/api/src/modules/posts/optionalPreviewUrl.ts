import { isStorageKeyOwnedByUser } from '../storage/storageKeyPolicy.js';

export type CreateMediaDownloadUrl = (storageKey: string) => Promise<string | undefined>;

export type CreateOptionalPreviewUrl = (storageKey: string | undefined, userId: string) => Promise<string | undefined>;

const previewUrlTimeoutMs = 1500;

/**
 * A short-lived preview link to one of the member's own stored files, or
 * undefined. Best-effort: no signer, a key outside the member's folder, a
 * signer slower than 1.5 s, an odd URL or a signer error never fails the
 * answer the link decorates, and provider errors never reach the member.
 * Shared by the post list and detail (`GET /posts`, `GET /posts/:id`) and the
 * post stats list (`GET /post-stats/posts`).
 */
export const createOptionalPreviewUrlReader = (
  createMediaDownloadUrl: CreateMediaDownloadUrl | undefined
): CreateOptionalPreviewUrl => async (storageKey, userId) => {
  if (
    !storageKey ||
    !createMediaDownloadUrl ||
    !isStorageKeyOwnedByUser({ videoS3Key: storageKey, userId })
  ) {
    return undefined;
  }

  let timeout: ReturnType<typeof setTimeout> | undefined;
  try {
    const rawUrl = await Promise.race([
      createMediaDownloadUrl(storageKey),
      new Promise<undefined>((resolve) => {
        timeout = setTimeout(() => resolve(undefined), previewUrlTimeoutMs);
      })
    ]);
    if (!rawUrl) return undefined;
    const url = new URL(rawUrl);
    return (url.protocol === 'https:' || url.protocol === 'http:') &&
      url.hostname && !url.username && !url.password
      ? rawUrl
      : undefined;
  } catch {
    // Media is temporary. A removed object or unavailable signer must not
    // hide an otherwise valid post or expose provider errors/signed URLs.
    return undefined;
  } finally {
    if (timeout !== undefined) clearTimeout(timeout);
  }
};
