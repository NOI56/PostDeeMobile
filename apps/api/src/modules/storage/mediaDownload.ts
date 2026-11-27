export const aiMediaDownloadMaxBytes = 200 * 1024 * 1024;
export const aiEditAudioDownloadMaxBytes = 25 * 1024 * 1024;
// Caption frames are small JPEG stills extracted by the app.
export const aiCaptionFrameMaxBytes = 5 * 1024 * 1024;
// Real-clip captions send the clip inline (base64, +33%) to Gemini, which
// rejects requests over 20 MB, so a larger clip can never succeed. Capping the
// download there bounds the memory one caption request can hold.
export const realClipCaptionClipMaxBytes = 15_000_000;

// 'audio' is the app's extracted M4A, 'video' a legacy full clip upload.
export type AiMediaFetchOptions = { kind: 'frame' | 'audio' | 'video'; maxBytes: number; signal?: AbortSignal };

export class MediaDownloadError extends Error {
  constructor(
    message: string,
    readonly statusCode: number,
    readonly code: string,
    // The size the storage declared, when known before reading the body.
    readonly declaredSizeBytes?: number
  ) {
    super(message);
  }
}

const readContentLength = (headers: Headers) => {
  const rawValue = headers.get('content-length');

  if (!rawValue) {
    return undefined;
  }

  const value = Number(rawValue);
  return Number.isFinite(value) && value >= 0 ? value : undefined;
};

export const createAiMediaTooLargeError = (declaredSizeBytes?: number) =>
  new MediaDownloadError(
    'Selected media is too large for AI processing',
    413,
    'AI_MEDIA_TOO_LARGE',
    declaredSizeBytes
  );

// Reads the body chunk by chunk so a missing or understated Content-Length
// cannot make the shared process buffer more than maxBytes.
const readBodyWithinLimit = async (body: ReadableStream<Uint8Array>, maxBytes: number, signal?: AbortSignal) => {
  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;

  const onAbort = () => { void reader.cancel(signal?.reason).catch(() => undefined); };
  signal?.addEventListener('abort', onAbort, { once: true });
  try {
    signal?.throwIfAborted();
    for (;;) {
      const { done, value } = await reader.read();
      signal?.throwIfAborted();

      if (done) {
        break;
      }

      total += value.byteLength;

      if (total > maxBytes) {
        await reader.cancel().catch(() => undefined);
        throw createAiMediaTooLargeError();
      }

      chunks.push(value);
    }

    const bytes = new Uint8Array(total);
    let offset = 0;

    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }

    return bytes;
  } finally {
    signal?.removeEventListener('abort', onAbort);
    reader.releaseLock();
  }
};

export const readAiMediaResponseBytes = async (
  response: Pick<Response, 'arrayBuffer' | 'headers'> & { body?: ReadableStream<Uint8Array> | null },
  maxBytes = aiMediaDownloadMaxBytes,
  signal?: AbortSignal
) => {
  signal?.throwIfAborted();
  const contentLength = readContentLength(response.headers);

  if (contentLength !== undefined && contentLength > maxBytes) {
    await response.body?.cancel().catch(() => undefined);
    throw createAiMediaTooLargeError(contentLength);
  }

  if (response.body) {
    return readBodyWithinLimit(response.body, maxBytes, signal);
  }

  const buffer = await response.arrayBuffer();
  signal?.throwIfAborted();

  if (buffer.byteLength > maxBytes) {
    throw createAiMediaTooLargeError();
  }

  return new Uint8Array(buffer);
};
