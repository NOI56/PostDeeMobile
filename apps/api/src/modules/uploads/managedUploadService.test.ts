import { describe, expect, it, vi } from 'vitest';

import { MultipartCompletionRejectedError } from '../storage/videoStorage.js';
import { createInMemoryUploadSessionStore } from './uploadSessionStore.js';
import {
  createManagedUploadService,
  type ManagedMultipartStorage
} from './managedUploadService.js';

const createStorage = (): ManagedMultipartStorage => ({
  createUpload: vi.fn(async () => ({
    storageUploadId: 'r2-upload-1',
    videoS3Key: 'uploads/seller-1/object/video.mp4',
    createdAt: '2026-07-13T10:00:00.000Z'
  })),
  createPartUpload: vi.fn(async ({ sizeBytes }) => ({
    uploadUrl: 'https://r2.test/part',
    uploadExpiresAt: '2026-07-13T10:05:00.000Z',
    uploadHeaders: { 'Content-Length': String(sizeBytes) }
  })),
  completeUpload: vi.fn(async () => undefined),
  abortUpload: vi.fn(async () => undefined),
  getCompletedObjectSize: vi.fn(async () => undefined),
  listUploadsForOwner: vi.fn(async () => [])
});

const metadata = {
  fileName: 'video.mp4',
  contentType: 'video/mp4',
  sizeBytes: 17
};

const createService = ({ completionDrainSeconds = 120, partSizeBytes = 8 } = {}) => {
  let clock = new Date('2026-07-13T10:00:00.000Z');
  const storage = createStorage();
  const store = createInMemoryUploadSessionStore({
    now: () => clock.toISOString()
  });
  const service = createManagedUploadService({
    storage,
    store,
    partSizeBytes,
    sessionExpiresSeconds: 3600,
    now: () => clock,
    idFactory: () => 'session-1',
    completionDrainSeconds
  });
  const advanceTo = (iso: string) => {
    clock = new Date(iso);
  };

  return { service, storage, store, advanceTo };
};

const allParts = [
  { partNumber: 1, etag: 'etag-1' },
  { partNumber: 2, etag: 'etag-2' },
  { partNumber: 3, etag: 'etag-3' }
];

// Past the default 120-second completion drain time.
const afterDrain = '2026-07-13T10:02:01.000Z';

const rejected = (name: string) =>
  new MultipartCompletionRejectedError(
    Object.assign(new Error(name), { name, $metadata: { httpStatusCode: name === 'NoSuchUpload' ? 404 : 400 } })
  );

describe('managed upload completion failures', () => {
  it('reopens a completion the object store rejected so it can be completed again', async () => {
    const { service, storage, store } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(rejected('InvalidPart'));

    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toMatchObject({
      statusCode: 409,
      code: 'UPLOAD_COMPLETION_FAILED'
    });
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('UPLOADING');

    await expect(service.complete('session-1', 'seller-1', allParts)).resolves.toMatchObject({
      id: 'session-1'
    });
    expect(storage.completeUpload).toHaveBeenCalledTimes(2);
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETED');
  });

  it('lets a member cancel an upload whose completion was rejected', async () => {
    const { service, storage, store } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(rejected('EntityTooSmall'));

    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toMatchObject({
      code: 'UPLOAD_COMPLETION_FAILED'
    });
    await expect(service.abort('session-1', 'seller-1')).resolves.toBeUndefined();

    expect(storage.abortUpload).toHaveBeenCalledWith({
      storageUploadId: 'r2-upload-1',
      videoS3Key: 'uploads/seller-1/object/video.mp4'
    });
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('ABORTED');
  });

  it('treats a rejected completion as done when the object already exists with the exact size', async () => {
    const { service, storage, store } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(rejected('NoSuchUpload'));
    vi.mocked(storage.getCompletedObjectSize).mockResolvedValue(metadata.sizeBytes);

    await expect(service.complete('session-1', 'seller-1', allParts)).resolves.toMatchObject({
      id: 'session-1'
    });
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETED');
  });

  it('recovers a lost completion response when the object exists with the exact size', async () => {
    const { service, storage, store } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(new Error('socket hang up'));
    vi.mocked(storage.getCompletedObjectSize).mockResolvedValue(metadata.sizeBytes);

    await expect(service.complete('session-1', 'seller-1', allParts)).resolves.toMatchObject({
      id: 'session-1'
    });
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETED');
  });

  it('keeps an unknown completion outcome COMPLETING inside the drain time', async () => {
    const { service, storage, store } = createService();
    await service.create(metadata, 'seller-1');
    const failure = new Error('socket hang up');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(failure);

    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toBe(failure);
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETING');

    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toMatchObject({
      statusCode: 409,
      code: 'UPLOAD_COMPLETION_IN_PROGRESS'
    });
    await expect(service.abort('session-1', 'seller-1')).rejects.toMatchObject({
      statusCode: 409,
      code: 'UPLOAD_COMPLETION_IN_PROGRESS'
    });
    expect(storage.completeUpload).toHaveBeenCalledOnce();
    expect(storage.abortUpload).not.toHaveBeenCalled();
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETING');
  });

  it('lets a member cancel an unknown completion once the drain time has passed', async () => {
    const { service, storage, store, advanceTo } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(new Error('socket hang up'));
    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toThrow('socket hang up');

    advanceTo(afterDrain);
    await expect(service.abort('session-1', 'seller-1')).resolves.toBeUndefined();

    expect(storage.abortUpload).toHaveBeenCalledOnce();
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('ABORTED');
  });

  it('completes again once the drain time of an unknown completion has passed', async () => {
    const { service, storage, store, advanceTo } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(new Error('socket hang up'));
    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toThrow('socket hang up');

    advanceTo(afterDrain);
    await expect(service.complete('session-1', 'seller-1', allParts)).resolves.toMatchObject({
      id: 'session-1'
    });

    expect(storage.completeUpload).toHaveBeenCalledTimes(2);
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETED');
  });

  it('refuses to cancel past the drain time when the object turned out to exist', async () => {
    const { service, storage, store, advanceTo } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(new Error('socket hang up'));
    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toThrow('socket hang up');

    advanceTo(afterDrain);
    vi.mocked(storage.getCompletedObjectSize).mockResolvedValue(metadata.sizeBytes);
    await expect(service.abort('session-1', 'seller-1')).rejects.toMatchObject({
      statusCode: 409,
      code: 'UPLOAD_ALREADY_COMPLETED'
    });

    expect(storage.abortUpload).not.toHaveBeenCalled();
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETED');
  });

  it('never reopens a completion still running in this process, however long it takes', async () => {
    const { service, storage, store, advanceTo } = createService();
    await service.create(metadata, 'seller-1');
    let releaseCompletion: (() => void) | undefined;
    vi.mocked(storage.completeUpload).mockImplementationOnce(
      () => new Promise<void>((resolve) => { releaseCompletion = resolve; })
    );
    const firstCompletion = service.complete('session-1', 'seller-1', allParts);
    await vi.waitFor(() => expect(storage.completeUpload).toHaveBeenCalledOnce());

    advanceTo(afterDrain);
    await expect(service.abort('session-1', 'seller-1')).rejects.toMatchObject({
      statusCode: 409,
      code: 'UPLOAD_COMPLETION_IN_PROGRESS'
    });
    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toMatchObject({
      statusCode: 409,
      code: 'UPLOAD_COMPLETION_IN_PROGRESS'
    });
    await service.sweepExpiredSessions();
    expect(storage.completeUpload).toHaveBeenCalledOnce();
    expect(storage.abortUpload).not.toHaveBeenCalled();
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETING');

    releaseCompletion?.();
    await expect(firstCompletion).resolves.toMatchObject({ id: 'session-1' });
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETED');
  });

  it('settles a slow completion by the drain rule once its call has failed', async () => {
    const { service, storage, store, advanceTo } = createService();
    await service.create(metadata, 'seller-1');
    let failCompletion: ((error: Error) => void) | undefined;
    vi.mocked(storage.completeUpload).mockImplementationOnce(
      () => new Promise<void>((_resolve, reject) => { failCompletion = reject; })
    );
    const firstCompletion = service.complete('session-1', 'seller-1', allParts);
    await vi.waitFor(() => expect(storage.completeUpload).toHaveBeenCalledOnce());

    advanceTo(afterDrain);
    const failure = new Error('socket hang up');
    failCompletion?.(failure);
    await expect(firstCompletion).rejects.toBe(failure);

    await expect(service.abort('session-1', 'seller-1')).resolves.toBeUndefined();
    expect(storage.abortUpload).toHaveBeenCalledOnce();
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('ABORTED');
  });

  it.each([
    { label: 'a rejected', failure: rejected('InvalidPart') },
    { label: 'an unknown', failure: new Error('socket hang up') }
  ])('keeps $label completion COMPLETING when the object check itself fails', async ({ failure }) => {
    const { service, storage, store } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.completeUpload).mockRejectedValueOnce(failure);
    vi.mocked(storage.getCompletedObjectSize).mockRejectedValue(new Error('HEAD failed'));

    await expect(service.complete('session-1', 'seller-1', allParts)).rejects.toBe(failure);
    expect((await store.getForOwner('session-1', 'seller-1'))?.status).toBe('COMPLETING');
  });
});

describe('managed upload service', () => {
  it('creates an opaque multipart session without exposing the storage upload id', async () => {
    const { service } = createService();

    await expect(service.create(metadata, 'seller-1')).resolves.toEqual({
      id: 'session-1',
      videoS3Key: 'uploads/seller-1/object/video.mp4',
      fileName: 'video.mp4',
      contentType: 'video/mp4',
      sizeBytes: 17,
      uploadProtocol: 'multipart-v1',
      partSizeBytes: 8,
      partCount: 3,
      sessionExpiresAt: '2026-07-13T11:00:00.000Z'
    });
  });

  it('calculates the final part length on the server', async () => {
    const { service, storage } = createService();
    await service.create(metadata, 'seller-1');

    const part = await service.createPart('session-1', 'seller-1', 3);

    expect(part).toMatchObject({
      partNumber: 3,
      sizeBytes: 1,
      uploadMethod: 'PUT',
      uploadHeaders: { 'Content-Length': '1' }
    });
    expect(storage.createPartUpload).toHaveBeenCalledWith(
      expect.objectContaining({ partNumber: 3, sizeBytes: 1 })
    );
  });

  it('requires every ETag before completing and sorts the storage request', async () => {
    const { service, storage } = createService();
    await service.create(metadata, 'seller-1');

    await expect(
      service.complete('session-1', 'seller-1', [
        { partNumber: 1, etag: 'etag-1' }
      ])
    ).rejects.toMatchObject({ code: 'UPLOAD_PARTS_INVALID' });

    await service.complete('session-1', 'seller-1', [
      { partNumber: 3, etag: 'etag-3' },
      { partNumber: 1, etag: 'etag-1' },
      { partNumber: 2, etag: 'etag-2' }
    ]);

    expect(storage.completeUpload).toHaveBeenCalledWith(
      expect.objectContaining({
        parts: [
          { partNumber: 1, eTag: 'etag-1' },
          { partNumber: 2, eTag: 'etag-2' },
          { partNumber: 3, eTag: 'etag-3' }
        ]
      })
    );
    await expect(service.get('session-1', 'seller-1')).resolves.toMatchObject({
      sessionStatus: 'COMPLETED'
    });
  });

  it('does not complete or abort the same upload twice while completion is in progress', async () => {
    const { service, storage } = createService();
    await service.create(metadata, 'seller-1');
    let releaseCompletion: (() => void) | undefined;
    vi.mocked(storage.completeUpload).mockImplementation(
      () =>
        new Promise<void>((resolve) => {
          releaseCompletion = resolve;
        })
    );
    const parts = [
      { partNumber: 1, etag: 'etag-1' },
      { partNumber: 2, etag: 'etag-2' },
      { partNumber: 3, etag: 'etag-3' }
    ];

    const firstCompletion = service.complete('session-1', 'seller-1', parts);
    await vi.waitFor(() => expect(storage.completeUpload).toHaveBeenCalledOnce());

    await expect(
      service.complete('session-1', 'seller-1', parts)
    ).rejects.toMatchObject({ code: 'UPLOAD_COMPLETION_IN_PROGRESS' });
    await expect(service.abort('session-1', 'seller-1')).rejects.toMatchObject({
      code: 'UPLOAD_COMPLETION_IN_PROGRESS'
    });
    expect(storage.abortUpload).not.toHaveBeenCalled();

    releaseCompletion?.();
    await expect(firstCompletion).resolves.toMatchObject({ id: 'session-1' });
  });

  it('retries an idempotent abort cleanup without reopening the session', async () => {
    const { service, storage } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.abortUpload)
      .mockRejectedValueOnce(new Error('temporary R2 error'))
      .mockResolvedValueOnce(undefined);

    await expect(service.abort('session-1', 'seller-1')).rejects.toThrow(
      'temporary R2 error'
    );
    await expect(service.abort('session-1', 'seller-1')).resolves.toBeUndefined();

    expect(storage.abortUpload).toHaveBeenCalledTimes(2);
    await expect(service.get('session-1', 'seller-1')).resolves.toMatchObject({
      sessionStatus: 'ABORTED'
    });
  });

  it('does not let stale completion overwrite account-deletion cleanup', async () => {
    const { service, storage } = createService({ completionDrainSeconds: 0 });
    await service.create(metadata, 'seller-1');
    let releaseCompletion: (() => void) | undefined;
    vi.mocked(storage.completeUpload).mockImplementation(
      () =>
        new Promise<void>((resolve) => {
          releaseCompletion = resolve;
        })
    );
    const completion = service.complete('session-1', 'seller-1', [
      { partNumber: 1, etag: 'etag-1' },
      { partNumber: 2, etag: 'etag-2' },
      { partNumber: 3, etag: 'etag-3' }
    ]);
    await vi.waitFor(() => expect(storage.completeUpload).toHaveBeenCalledOnce());

    await service.prepareOwnerDeletion('seller-1');
    releaseCompletion?.();

    await expect(completion).rejects.toMatchObject({
      code: 'UPLOAD_SESSION_NOT_ACTIVE'
    });
    await expect(service.get('session-1', 'seller-1')).resolves.toMatchObject({
      sessionStatus: 'ABORTED'
    });
  });

  it('reconciles a completed R2 object when the database acknowledgement failed', async () => {
    const { service, storage, store } = createService();
    await service.create(metadata, 'seller-1');
    vi.spyOn(store, 'markCompleted').mockRejectedValueOnce(
      new Error('temporary database error')
    );
    vi.mocked(storage.getCompletedObjectSize).mockResolvedValue(metadata.sizeBytes);

    await expect(
      service.complete('session-1', 'seller-1', [
        { partNumber: 1, etag: 'etag-1' },
        { partNumber: 2, etag: 'etag-2' },
        { partNumber: 3, etag: 'etag-3' }
      ])
    ).rejects.toThrow('temporary database error');

    await expect(service.get('session-1', 'seller-1')).resolves.toMatchObject({
      sessionStatus: 'COMPLETED'
    });
    expect(storage.getCompletedObjectSize).toHaveBeenCalledWith(
      'uploads/seller-1/object/video.mp4'
    );
  });

  it('blocks upload use after account deletion starts', async () => {
    const { service, store } = createService();
    await store.beginOwnerDeletion('seller-1');

    await expect(service.assertOwnerActive('seller-1')).rejects.toMatchObject({
      code: 'ACCOUNT_DELETION_IN_PROGRESS'
    });
    await expect(
      service.assertReadyForUse('seller-1', 'uploads/seller-1/legacy/video.mp4', {
        allowLegacy: true
      })
    ).rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
  });

  it('aborts a newly-created R2 upload when account deletion wins the race', async () => {
    const { service, storage, store } = createService();
    await store.beginOwnerDeletion('seller-1');

    await expect(service.create(metadata, 'seller-1')).rejects.toMatchObject({
      code: 'ACCOUNT_DELETION_IN_PROGRESS'
    });
    expect(storage.abortUpload).toHaveBeenCalledWith({
      storageUploadId: 'r2-upload-1',
      videoS3Key: 'uploads/seller-1/object/video.mp4'
    });
  });

  it('allows downstream use only after the managed upload is completed', async () => {
    const { service } = createService();
    const upload = await service.create(metadata, 'seller-1');

    await expect(
      service.assertReadyForUse('seller-1', upload.videoS3Key, {
        allowLegacy: true
      })
    ).rejects.toMatchObject({ code: 'UPLOAD_NOT_READY' });

    await service.complete('session-1', 'seller-1', [
      { partNumber: 1, etag: 'etag-1' },
      { partNumber: 2, etag: 'etag-2' },
      { partNumber: 3, etag: 'etag-3' }
    ]);

    await expect(
      service.assertReadyForUse('seller-1', upload.videoS3Key, {
        allowLegacy: false
      })
    ).resolves.toBeUndefined();
  });

  it('allows a completed JPEG upload that satisfies use-specific constraints', async () => {
    const { service } = createService({ partSizeBytes: 2_048 });
    const upload = await service.create(
      {
        fileName: 'cover.jpg',
        contentType: 'IMAGE/JPEG; charset=binary',
        sizeBytes: 1_024
      },
      'seller-1'
    );
    await service.complete('session-1', 'seller-1', [
      { partNumber: 1, etag: 'etag-1' }
    ]);

    await expect(
      service.assertReadyForUse('seller-1', upload.videoS3Key, {
        allowLegacy: false,
        acceptedContentTypes: ['image/jpeg', 'image/png'],
        maxSizeBytes: 2 * 1024 * 1024
      })
    ).resolves.toBeUndefined();
  });

  it('rejects a completed upload whose declared content type is not accepted', async () => {
    const { service } = createService({ partSizeBytes: 2_048 });
    const upload = await service.create(
      {
        fileName: 'cover.webp',
        contentType: 'image/webp',
        sizeBytes: 1_024
      },
      'seller-1'
    );
    await service.complete('session-1', 'seller-1', [
      { partNumber: 1, etag: 'etag-1' }
    ]);

    await expect(
      service.assertReadyForUse('seller-1', upload.videoS3Key, {
        allowLegacy: false,
        acceptedContentTypes: ['image/jpeg', 'image/png'],
        maxSizeBytes: 2 * 1024 * 1024
      })
    ).rejects.toMatchObject({
      statusCode: 415,
      code: 'UPLOAD_CONTENT_TYPE_NOT_ALLOWED'
    });
  });

  it('rejects a completed upload that exceeds its use-specific size limit', async () => {
    const maxSizeBytes = 2 * 1024 * 1024;
    const { service } = createService({ partSizeBytes: maxSizeBytes + 2 });
    const upload = await service.create(
      {
        fileName: 'cover.png',
        contentType: 'image/png',
        sizeBytes: maxSizeBytes + 1
      },
      'seller-1'
    );
    await service.complete('session-1', 'seller-1', [
      { partNumber: 1, etag: 'etag-1' }
    ]);

    await expect(
      service.assertReadyForUse('seller-1', upload.videoS3Key, {
        allowLegacy: false,
        acceptedContentTypes: ['image/jpeg', 'image/png'],
        maxSizeBytes
      })
    ).rejects.toMatchObject({
      statusCode: 413,
      code: 'UPLOAD_FILE_TOO_LARGE'
    });
  });

  it('reports an incomplete upload before applying use-specific constraints', async () => {
    const { service } = createService({ partSizeBytes: 2_048 });
    const upload = await service.create(
      {
        fileName: 'cover.webp',
        contentType: 'image/webp',
        sizeBytes: 1_024
      },
      'seller-1'
    );

    await expect(
      service.assertReadyForUse('seller-1', upload.videoS3Key, {
        allowLegacy: false,
        acceptedContentTypes: ['image/jpeg', 'image/png'],
        maxSizeBytes: 2 * 1024 * 1024
      })
    ).rejects.toMatchObject({ code: 'UPLOAD_NOT_READY' });
  });

  it('allows keys without a session only during the legacy migration window', async () => {
    const { service } = createService();
    const legacyKey = 'uploads/seller-1/legacy/video.mp4';

    await expect(
      service.assertReadyForUse('seller-1', legacyKey, {
        allowLegacy: true,
        acceptedContentTypes: ['image/jpeg', 'image/png'],
        maxSizeBytes: 2 * 1024 * 1024
      })
    ).resolves.toBeUndefined();
    await expect(
      service.assertReadyForUse('seller-1', legacyKey, { allowLegacy: false })
    ).rejects.toMatchObject({ code: 'UPLOAD_CONFIRMATION_REQUIRED' });
  });

  it('aborts persisted and orphaned multipart uploads before account cleanup', async () => {
    const { service, storage } = createService();
    await service.create(metadata, 'seller-1');
    vi.mocked(storage.listUploadsForOwner).mockResolvedValue([
      {
        storageUploadId: 'r2-upload-1',
        videoS3Key: 'uploads/seller-1/object/video.mp4'
      },
      {
        storageUploadId: 'orphan-r2-upload',
        videoS3Key: 'uploads/seller-1/orphan/video.mp4'
      }
    ]);

    await service.prepareOwnerDeletion('seller-1');

    expect(storage.abortUpload).toHaveBeenCalledTimes(2);
    expect(storage.abortUpload).toHaveBeenCalledWith({
      storageUploadId: 'orphan-r2-upload',
      videoS3Key: 'uploads/seller-1/orphan/video.mp4'
    });
  });
});
