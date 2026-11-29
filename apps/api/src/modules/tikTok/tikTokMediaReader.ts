/**
 * Reads a stored video in byte ranges for TikTok's FILE_UPLOAD
 * (TIKTOK_PUBLISHER=direct). One short-lived signed GET URL per send; the
 * size comes from a one-byte range, then each chunk is one ranged GET, so a
 * worker holds at most one chunk in memory.
 *
 * Errors carry fixed text only: never the signed URL or the storage key.
 */

export type TikTokMediaFile = {
  size: number;
  // Inclusive byte range, at most `maxRangeBytes` long.
  readRange: (firstByte: number, lastByte: number) => Promise<Uint8Array>;
};

export type TikTokMediaReader = {
  open: (storageKey: string) => Promise<TikTokMediaFile>;
};

/** The stored video could not be read; the send is tried again later. */
export class TikTokMediaReadError extends Error {
  constructor(readonly detail: string) {
    super(`Video read failed: ${detail}`);
    this.name = 'TikTokMediaReadError';
  }
}

type RangeResponse = {
  status: number;
  headers: { get: (name: string) => string | null };
  arrayBuffer: () => Promise<ArrayBuffer>;
  body?: { cancel?: () => Promise<void> } | null;
};

export type RangeFetch = (url: string, init: RequestInit) => Promise<RangeResponse>;

const contentRangePattern = /^bytes (\d+)-(\d+)\/(\d+)$/;

export const createSignedRangeMediaReader = ({
  createDownloadUrl,
  fetchImpl = fetch as unknown as RangeFetch,
  timeoutMs = 120_000,
  maxRangeBytes = 32 * 1024 * 1024
}: {
  // A signed GET URL for the stored object (createDownloadAccess).
  createDownloadUrl: (storageKey: string) => Promise<string>;
  fetchImpl?: RangeFetch;
  timeoutMs?: number;
  maxRangeBytes?: number;
}): TikTokMediaReader => {
  const discard = async (response: RangeResponse) => {
    try {
      await response.body?.cancel?.();
    } catch {
      // Nothing more to read.
    }
  };

  // GET one inclusive range; the answer must be exactly that range.
  const readRange = async (url: string, firstByte: number, lastByte: number, size?: number) => {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), Math.max(1, timeoutMs));
    try {
      let response: RangeResponse;
      try {
        response = await fetchImpl(url, {
          method: 'GET',
          headers: { Range: `bytes=${firstByte}-${lastByte}` },
          redirect: 'error',
          signal: controller.signal
        });
      } catch {
        throw new TikTokMediaReadError('storage unreachable');
      }
      const match = contentRangePattern.exec(response.headers.get('content-range')?.trim() ?? '');
      const expected = lastByte - firstByte + 1;
      const declaredLength = response.headers.get('content-length');
      if (response.status !== 206 || !match || Number(match[1]) !== firstByte || Number(match[2]) !== lastByte ||
          (size !== undefined && Number(match[3]) !== size) ||
          (declaredLength !== null && Number(declaredLength) !== expected)) {
        // Never read a whole object that ignored the range.
        await discard(response);
        throw new TikTokMediaReadError(`unexpected range answer ${response.status}`);
      }
      let bytes: Uint8Array;
      try {
        bytes = new Uint8Array(await response.arrayBuffer());
      } catch {
        throw new TikTokMediaReadError('storage read interrupted');
      }
      if (bytes.byteLength !== expected) throw new TikTokMediaReadError('short range');
      return { bytes, total: Number(match[3]) };
    } finally {
      clearTimeout(timer);
    }
  };

  return {
    open: async (storageKey) => {
      let url: string;
      try {
        url = await createDownloadUrl(storageKey);
      } catch {
        throw new TikTokMediaReadError('media URL unavailable');
      }
      const { total } = await readRange(url, 0, 0);
      if (!Number.isSafeInteger(total) || total <= 0) throw new TikTokMediaReadError('unknown size');
      return {
        size: total,
        readRange: async (firstByte, lastByte) => {
          if (!Number.isSafeInteger(firstByte) || !Number.isSafeInteger(lastByte) || firstByte < 0 ||
              lastByte < firstByte || lastByte >= total || lastByte - firstByte + 1 > maxRangeBytes) {
            throw new RangeError('Video range is outside the file');
          }
          return (await readRange(url, firstByte, lastByte, total)).bytes;
        }
      };
    }
  };
};
