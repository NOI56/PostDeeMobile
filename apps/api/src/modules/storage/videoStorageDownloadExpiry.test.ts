import { describe, expect, it, vi } from 'vitest';

import { createR2VideoStorage, maxDownloadExpiresSeconds, readDownloadExpiresSeconds } from './videoStorage.js';

const createStorage = () => {
  const client = {
    createPresignedUploadUrl: vi.fn(async () => 'https://r2.local/upload-url'),
    createPresignedDownloadUrl: vi.fn(async () => 'https://r2.local/download-url'),
    deleteObject: vi.fn(async () => undefined)
  };
  return { client, storage: createR2VideoStorage({ bucket: 'postdee-media', client, uploadExpiresSeconds: 300 }) };
};

describe('signed download lifetime', () => {
  it('keeps the usual hour when nothing longer is asked', async () => {
    const { client, storage } = createStorage();

    await storage.createDownloadAccess('uploads/a/cover.jpg');

    expect(client.createPresignedDownloadUrl).toHaveBeenCalledWith({
      bucket: 'postdee-media', key: 'uploads/a/cover.jpg', expiresInSeconds: 3600
    });
  });

  it('lasts as long as asked, up to the 7 days a signed URL can live', async () => {
    const { client, storage } = createStorage();

    const access = await storage.createDownloadAccess('uploads/a/cover.jpg', { minExpiresInSeconds: 2 * 86_400 });
    await storage.createDownloadAccess('uploads/a/cover.jpg', { minExpiresInSeconds: 30 * 86_400 });

    expect(client.createPresignedDownloadUrl).toHaveBeenNthCalledWith(1, expect.objectContaining({ expiresInSeconds: 2 * 86_400 }));
    expect(client.createPresignedDownloadUrl).toHaveBeenNthCalledWith(2, expect.objectContaining({ expiresInSeconds: 7 * 86_400 }));
    expect(Date.parse(access.downloadExpiresAt!) - Date.now()).toBeGreaterThan(2 * 86_400_000 - 60_000);
  });

  it('never goes below the usual lifetime or reads a bad value as longer', () => {
    expect(maxDownloadExpiresSeconds).toBe(604_800);
    expect(readDownloadExpiresSeconds(300, { minExpiresInSeconds: 60 })).toBe(3600);
    expect(readDownloadExpiresSeconds(7200)).toBe(7200);
    expect(readDownloadExpiresSeconds(300, { minExpiresInSeconds: Number.NaN })).toBe(3600);
    expect(readDownloadExpiresSeconds(300, { minExpiresInSeconds: 5400.2 })).toBe(5401);
  });
});
