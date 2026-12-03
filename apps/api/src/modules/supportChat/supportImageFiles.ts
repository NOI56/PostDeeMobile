import type { VideoStorage } from '../storage/videoStorage.js';
import { supportImageMaxBytes, type CleanSupportImage } from './supportImage.js';

/**
 * Where support pictures are kept: the same private storage as videos, under
 * the member's own uploads/<owner>/ prefix (account deletion removes that
 * prefix). The API writes and reads the bytes itself with short-lived signed
 * URLs, like Store link images; the app never gets a storage address. These
 * are not managed upload sessions, so the unused-upload cleanup never sees
 * them; the support image retention sweep deletes them instead. The mock
 * storage keeps bytes in this process only.
 */
export type SupportImageFiles = {
  save: (input: { userId: string; image: CleanSupportImage }) => Promise<{ id: string; storageKey: string }>;
  read: (storageKey: string) => Promise<Buffer>;
  remove: (storageKey: string) => Promise<void>;
};

const readBounded = async (response: Response) => {
  const length = Number(response.headers.get('content-length'));
  if (length > supportImageMaxBytes || !response.body) throw new Error('Support image download is too large');
  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > supportImageMaxBytes) throw new Error('Support image download is too large');
      chunks.push(value);
    }
  } finally { await reader.cancel(); }
  return Buffer.concat(chunks);
};

export const createSupportImageFiles = ({ storage, fetcher = fetch }: { storage: VideoStorage; fetcher?: typeof fetch }): SupportImageFiles => {
  const mockFiles = new Map<string, Buffer>();
  return {
    save: async ({ userId, image }) => {
      const upload = await storage.createUpload({ fileName: `support-image.${image.extension}`, contentType: image.contentType,
        sizeBytes: image.bytes.length }, userId);
      try {
        if (upload.storageProvider === 'mock-s3') {
          mockFiles.set(upload.videoS3Key, Buffer.from(image.bytes));
        } else {
          if (!upload.uploadUrl || upload.uploadMethod !== 'PUT') throw new Error('Support image upload is unavailable');
          const response = await fetcher(upload.uploadUrl, { method: 'PUT', headers: upload.uploadHeaders, body: image.bytes,
            redirect: 'error', signal: AbortSignal.timeout(20_000) });
          if (!response.ok) throw new Error('Support image upload failed');
        }
      } catch (error) {
        try { await storage.deleteVideo(upload.videoS3Key); } catch { /* Account deletion still removes the owner prefix. */ }
        throw error;
      }
      return { id: upload.id, storageKey: upload.videoS3Key };
    },
    read: async storageKey => {
      const mock = mockFiles.get(storageKey);
      if (mock) return Buffer.from(mock);
      const access = await storage.createDownloadAccess(storageKey);
      if (access.accessType !== 'signed-url' || !access.downloadUrl) throw new Error('Support image download is unavailable');
      const response = await fetcher(access.downloadUrl, { redirect: 'error', signal: AbortSignal.timeout(12_000) });
      if (!response.ok) throw new Error('Support image download failed');
      return readBounded(response);
    },
    remove: async storageKey => {
      mockFiles.delete(storageKey);
      await storage.deleteVideo(storageKey);
    }
  };
};
