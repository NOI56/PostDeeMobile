import { Buffer } from 'node:buffer';
import { randomBytes } from 'node:crypto';

import { describe, expect, it, vi } from 'vitest';

import {
  createGeminiRealClipCaptionProvider,
  encodeEvidenceRequestBody,
  type RealClipCaptionGenerateInput,
  type RealClipMediaPart
} from './realClipCaptionProvider.js';

const bytes = (length: number) => new Uint8Array(randomBytes(length));

// The evidence stage carries only fixed instructions and the media (no
// seller text), so its JSON around the media is the same for every clip.
const input = (audio: RealClipMediaPart, frames: RealClipMediaPart[] = []): RealClipCaptionGenerateInput => ({
  request: { videoS3Key: 'uploads/u/clip/video.mp4', selectedFrameKeys: [], deleteAfterUse: false },
  mode: 'AUDIO_WITH_FRAMES',
  audio,
  frames
});

// The request the evidence stage sent before the body was built as bytes.
const inlineDataJson = (value: RealClipCaptionGenerateInput) => {
  const body = JSON.parse(encodeEvidenceRequestBody(value).toString('utf8')) as {
    systemInstruction: unknown;
    contents: Array<{ role: string; parts: Array<{ text?: string }> }>;
    generationConfig: unknown;
  };
  const media = [value.audio as RealClipMediaPart, ...(value.frames ?? [])];
  return JSON.stringify({
    systemInstruction: body.systemInstruction,
    contents: [{
      role: 'user',
      parts: [
        ...media.map((part) => ({ inlineData: { mimeType: part.mimeType, data: Buffer.from(part.data).toString('base64') } })),
        { text: body.contents[0].parts.at(-1)!.text }
      ]
    }],
    generationConfig: body.generationConfig
  });
};

describe('evidence request body', () => {
  it.each([
    ['a tiny clip', 1, 0],
    ['a clip one byte past a chunk', 3 * 256 * 1024 + 1, 0],
    ['a 15 MB clip with ten frames', 15_000_000, 10],
    ['an empty clip with odd-sized frames', 0, 3]
  ])('is byte for byte the inline-data JSON for %s', (_label, clipBytes, frameCount) => {
    const value = input(
      { data: bytes(clipBytes), mimeType: 'video/mp4' },
      Array.from({ length: frameCount }, (_unused, index) => ({ data: bytes(150_000 + index), mimeType: 'image/jpeg' }))
    );
    expect(encodeEvidenceRequestBody(value).toString('utf8')).toBe(inlineDataJson(value));
  });

  it('sends one shared body to the primary and the backup model', async () => {
    const evidenceBodies: unknown[] = [];
    const fetchImpl = vi.fn(async (_url: string, init: RequestInit) => {
      const body = init.body;
      if (body instanceof Uint8Array) evidenceBodies.push(body);
      // Both models stall on the evidence stage until the caption ends.
      return new Promise<never>((_resolve, reject) => {
        // eslint-disable-next-line @typescript-eslint/prefer-promise-reject-errors -- mimics fetch rejecting with the abort reason
        init.signal?.addEventListener('abort', () => reject(init.signal!.reason), { once: true });
      });
    });
    const provider = createGeminiRealClipCaptionProvider({
      apiKey: 'test', model: 'primary-model', backupModel: 'backup-model', hedgeDelayMs: 10, fetchImpl,
      requestTimeoutMs: 60_000
    });
    const controller = new AbortController();
    const running = provider.generate({ ...input({ data: bytes(1_000), mimeType: 'video/mp4' }), signal: controller.signal })
      .catch(() => undefined);
    await vi.waitFor(() => expect(evidenceBodies).toHaveLength(2));
    controller.abort();
    await running;

    expect(fetchImpl.mock.calls.map(([url]) => /models\/([^:]+):/u.exec(url)![1])).toEqual(['primary-model', 'backup-model']);
    expect(evidenceBodies[0]).toBe(evidenceBodies[1]);
  });
});
