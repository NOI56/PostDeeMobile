import { randomUUID } from 'node:crypto';

import {
  MultipartCompletionRejectedError,
  type UploadMetadata
} from '../storage/videoStorage.js';
import {
  UploadSessionConflictError,
  type UploadSession,
  type UploadSessionStore
} from './uploadSessionStore.js';
import { unusedUploadReleaseCutoff } from './unusedUploadRelease.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';

export const multipartUploadProtocol = 'multipart-v1' as const;

export type CompletedUploadPart = {
  partNumber: number;
  etag: string;
};

export type ManagedUploadResult = {
  id: string;
  videoS3Key: string;
  fileName: string;
  contentType: string;
  sizeBytes: number;
  uploadProtocol: typeof multipartUploadProtocol;
  partSizeBytes: number;
  partCount: number;
  sessionExpiresAt: string;
};

export type ManagedUploadPartResult = {
  partNumber: number;
  sizeBytes: number;
  uploadUrl: string;
  uploadMethod: 'PUT';
  uploadHeaders: Record<string, string>;
  uploadExpiresAt: string;
};

export type ManagedUploadUseOptions = {
  allowLegacy: boolean;
  acceptedContentTypes?: readonly string[];
  maxSizeBytes?: number;
};

export type ManagedMultipartStorage = {
  createUpload: (
    metadata: UploadMetadata,
    ownerId: string
  ) => Promise<{
    storageUploadId: string;
    videoS3Key: string;
    createdAt: string;
  }>;
  createPartUpload: (input: {
    storageUploadId: string;
    videoS3Key: string;
    partNumber: number;
    sizeBytes: number;
  }) => Promise<{
    uploadUrl: string;
    uploadExpiresAt: string;
    uploadHeaders?: Record<string, string>;
  }>;
  completeUpload: (input: {
    storageUploadId: string;
    videoS3Key: string;
    parts: Array<{ partNumber: number; eTag: string }>;
  }) => Promise<void>;
  abortUpload: (input: {
    storageUploadId: string;
    videoS3Key: string;
  }) => Promise<void>;
  getCompletedObjectSize: (videoS3Key: string) => Promise<number | undefined>;
  listUploadsForOwner: (ownerId: string) => Promise<
    Array<{
      storageUploadId: string;
      videoS3Key: string;
      createdAt?: string;
    }>
  >;
};

export type ManagedUploadService = {
  assertOwnerActive: (ownerId: string) => Promise<void>;
  create: (metadata: UploadMetadata, ownerId: string) => Promise<ManagedUploadResult>;
  createPart: (
    id: string,
    ownerId: string,
    partNumber: number
  ) => Promise<ManagedUploadPartResult>;
  complete: (
    id: string,
    ownerId: string,
    parts: CompletedUploadPart[]
  ) => Promise<ManagedUploadResult>;
  get: (id: string, ownerId: string) => Promise<{
    sessionStatus: UploadSession['status'];
    upload: ManagedUploadResult;
  }>;
  abort: (id: string, ownerId: string) => Promise<void>;
  assertReadyForUse: (
    ownerId: string,
    videoS3Key: string,
    options: ManagedUploadUseOptions
  ) => Promise<void>;
  prepareOwnerDeletion: (ownerId: string) => Promise<void>;
  finishOwnerDeletion: (ownerId: string) => Promise<void>;
  // Settles COMPLETING sessions past the completion drain time (COMPLETED or
  // back to UPLOADING), then aborts the R2 multipart upload of each expired
  // UPLOADING session and retires the session, at most `limit` of each per
  // call. Where the store supports it, it then hands completed uploads that
  // no post names to the released-file cleanup (unusedUploadRelease.ts).
  // Failures count in `failed` and are retried by a later sweep.
  sweepExpiredSessions: (options?: { limit?: number }) => Promise<ExpiredUploadSweepResult>;
};

// `released` is present only where the store releases unused uploads.
export type ExpiredUploadSweepResult = { retired: number; failed: number; released?: number };

export const defaultExpiredUploadSweepLimit = 25;

export class ManagedUploadServiceError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string
  ) {
    super(message);
    this.name = 'ManagedUploadServiceError';
  }
}

const toUploadResult = (session: UploadSession): ManagedUploadResult => ({
  id: session.id,
  videoS3Key: session.videoS3Key,
  fileName: session.fileName,
  contentType: session.contentType,
  sizeBytes: session.sizeBytes,
  uploadProtocol: multipartUploadProtocol,
  partSizeBytes: session.partSizeBytes,
  partCount: session.partCount,
  sessionExpiresAt: session.expiresAt
});

const normalizeContentType = (contentType: string) =>
  contentType.split(';', 1)[0]?.trim().toLowerCase() ?? '';

const mapStoreError = (error: unknown): never => {
  if (!(error instanceof UploadSessionConflictError)) {
    throw error;
  }

  const statusCode = error.code === 'UPLOAD_SESSION_EXPIRED' ? 410 : 409;
  throw new ManagedUploadServiceError(statusCode, error.code, error.message);
};

const requireSession = async (
  store: UploadSessionStore,
  id: string,
  ownerId: string
) => {
  const session = await store.getForOwner(id, ownerId);

  if (!session) {
    throw new ManagedUploadServiceError(404, 'UPLOAD_SESSION_NOT_FOUND', 'Upload not found.');
  }

  return session;
};

const validateParts = (parts: CompletedUploadPart[], partCount: number) => {
  if (parts.length !== partCount) {
    throw new ManagedUploadServiceError(
      400,
      'UPLOAD_PARTS_INVALID',
      'Every upload part is required before completion.'
    );
  }

  const sorted = [...parts].sort((left, right) => left.partNumber - right.partNumber);

  for (let index = 0; index < sorted.length; index += 1) {
    const part = sorted[index];
    const expectedPartNumber = index + 1;
    const etag = part?.etag.trim() ?? '';

    if (
      part?.partNumber !== expectedPartNumber ||
      etag.length === 0 ||
      etag.length > 256 ||
      /[\r\n]/.test(etag)
    ) {
      throw new ManagedUploadServiceError(
        400,
        'UPLOAD_PARTS_INVALID',
        'Upload parts must be consecutive and include valid ETags.'
      );
    }
  }

  return sorted;
};

export const createManagedUploadService = ({
  storage,
  store,
  partSizeBytes,
  sessionExpiresSeconds,
  now = () => new Date(),
  idFactory = randomUUID,
  completionDrainSeconds = 120,
  expiredSessionGraceSeconds = 300
}: {
  storage: ManagedMultipartStorage;
  store: UploadSessionStore;
  partSizeBytes: number;
  sessionExpiresSeconds: number;
  now?: () => Date;
  idFactory?: () => string;
  completionDrainSeconds?: number;
  expiredSessionGraceSeconds?: number;
}): ManagedUploadService => {
  const reconcileCompletion = async (session: UploadSession) => {
    if (session.status !== 'COMPLETING') {
      return session;
    }

    const completedObjectSize = await storage.getCompletedObjectSize(
      session.videoS3Key
    );

    if (completedObjectSize !== session.sizeBytes) {
      return session;
    }

    try {
      return await store.markCompleted(session.id, now().toISOString());
    } catch (error) {
      return mapStoreError(error);
    }
  };

  // COMPLETING means "a storage completion may be in flight". It ends as
  // COMPLETED once the object exists with the exact size. A completion that
  // started at least `completionDrainSeconds` ago and still has no object is
  // presumed lost and goes back to UPLOADING, where the member can complete
  // again or abort and the expiry sweep can retire it. Inside the drain time
  // the session stays COMPLETING.
  // Session ids whose storage completion call is running in this process. The
  // guard is per process and covers the API's single-instance deployment; a
  // completion started by a process that has since stopped is not in the set,
  // so the drain rule still settles it.
  const runningCompletions = new Set<string>();

  const settleStaleCompletion = async (session: UploadSession) => {
    if (session.status !== 'COMPLETING') {
      return session;
    }

    const reconciled = await reconcileCompletion(session);

    if (reconciled.status !== 'COMPLETING') {
      return reconciled;
    }

    // Slow, not lost: never reopen it under the running request.
    if (runningCompletions.has(reconciled.id)) {
      return reconciled;
    }

    const startedAt = Date.parse(reconciled.operationStartedAt ?? reconciled.updatedAt);

    if (now().getTime() - startedAt < completionDrainSeconds * 1000) {
      return reconciled;
    }

    try {
      return await store.reopenCompletion(reconciled.id);
    } catch (error) {
      return mapStoreError(error);
    }
  };

  return {
  assertOwnerActive: async (ownerId) => {
    try {
      await store.assertOwnerActive(ownerId);
    } catch (error) {
      return mapStoreError(error);
    }
  },
  create: async (metadata, ownerId) => {
    const storageUpload = await storage.createUpload(metadata, ownerId);
    const currentTime = now();

    try {
      const session = await store.createForActiveOwner({
        id: idFactory(),
        ownerId,
        storageUploadId: storageUpload.storageUploadId,
        videoS3Key: storageUpload.videoS3Key,
        fileName: metadata.fileName,
        contentType: metadata.contentType,
        sizeBytes: metadata.sizeBytes,
        partSizeBytes,
        partCount: Math.ceil(metadata.sizeBytes / partSizeBytes),
        expiresAt: new Date(
          currentTime.getTime() + sessionExpiresSeconds * 1000
        ).toISOString()
      });

      return toUploadResult(session);
    } catch (error) {
      await storage
        .abortUpload({
          storageUploadId: storageUpload.storageUploadId,
          videoS3Key: storageUpload.videoS3Key
        })
        .catch(() => undefined);
      return mapStoreError(error);
    }
  },
  createPart: async (id, ownerId, partNumber) => {
    await requireSession(store, id, ownerId);
    let session: UploadSession;

    try {
      session = await store.getUploadableForOwner({
        id,
        ownerId,
        now: now().toISOString()
      });
    } catch (error) {
      return mapStoreError(error);
    }

    if (!Number.isInteger(partNumber) || partNumber < 1 || partNumber > session.partCount) {
      throw new ManagedUploadServiceError(
        400,
        'UPLOAD_PART_NUMBER_INVALID',
        'Upload part number is outside the session range.'
      );
    }

    const isLastPart = partNumber === session.partCount;
    const sizeBytes = isLastPart
      ? session.sizeBytes - session.partSizeBytes * (session.partCount - 1)
      : session.partSizeBytes;
    const part = await storage.createPartUpload({
      storageUploadId: session.storageUploadId,
      videoS3Key: session.videoS3Key,
      partNumber,
      sizeBytes
    });

    return {
      partNumber,
      sizeBytes,
      uploadUrl: part.uploadUrl,
      uploadMethod: 'PUT',
      uploadHeaders: {
        'Content-Length': String(sizeBytes),
        ...part.uploadHeaders
      },
      uploadExpiresAt: part.uploadExpiresAt
    };
  },
  complete: async (id, ownerId, parts) => {
    const existing = await settleStaleCompletion(
      await requireSession(store, id, ownerId)
    );

    if (existing.status === 'COMPLETED') {
      return toUploadResult(existing);
    }

    if (existing.status === 'COMPLETING') {
      throw new ManagedUploadServiceError(
        409,
        'UPLOAD_COMPLETION_IN_PROGRESS',
        'Upload completion is still in progress.'
      );
    }

    // A reopened session continues here like any UPLOADING one.
    const sortedParts = validateParts(parts, existing.partCount);
    let session: UploadSession;

    try {
      session = await store.beginCompletion({
        id,
        ownerId,
        now: now().toISOString()
      });
    } catch (error) {
      return mapStoreError(error);
    }

    try {
      runningCompletions.add(id);

      try {
        await storage.completeUpload({
          storageUploadId: session.storageUploadId,
          videoS3Key: session.videoS3Key,
          parts: sortedParts.map(({ partNumber, etag }) => ({
            partNumber,
            eTag: etag
          }))
        });
      } finally {
        // Cleared before the reconcile and reopen below, which belong to this
        // same request.
        runningCompletions.delete(id);
      }
    } catch (completionError) {
      // The object may exist anyway: the response was lost, or an earlier
      // attempt already completed it (which the store reports as NoSuchUpload).
      let reconciled: UploadSession;

      try {
        reconciled = await reconcileCompletion(session);
      } catch {
        // Outcome unknown: stay COMPLETING and report the original failure.
        throw completionError;
      }

      if (reconciled.status === 'COMPLETED') {
        return toUploadResult(reconciled);
      }

      if (!(completionError instanceof MultipartCompletionRejectedError)) {
        // Unknown outcome: stay COMPLETING until the drain time has passed.
        throw completionError;
      }

      let reopened: UploadSession;

      try {
        reopened = await store.reopenCompletion(id);
      } catch (error) {
        return mapStoreError(error);
      }

      if (reopened.status === 'COMPLETED') {
        return toUploadResult(reopened);
      }

      throw new ManagedUploadServiceError(
        409,
        'UPLOAD_COMPLETION_FAILED',
        'The upload could not be finalized. Complete it again or cancel the upload.'
      );
    }

    try {
      return toUploadResult(await store.markCompleted(id, now().toISOString()));
    } catch (error) {
      return mapStoreError(error);
    }
  },
  get: async (id, ownerId) => {
    const session = await reconcileCompletion(
      await requireSession(store, id, ownerId)
    );
    return {
      sessionStatus: session.status,
      upload: toUploadResult(session)
    };
  },
  abort: async (id, ownerId) => {
    const existing = await settleStaleCompletion(
      await requireSession(store, id, ownerId)
    );

    if (existing.status === 'COMPLETED') {
      throw new ManagedUploadServiceError(
        409,
        'UPLOAD_ALREADY_COMPLETED',
        'Completed uploads cannot be aborted.'
      );
    }

    if (existing.status === 'COMPLETING') {
      throw new ManagedUploadServiceError(
        409,
        'UPLOAD_COMPLETION_IN_PROGRESS',
        'Upload completion is still in progress.'
      );
    }

    let session: UploadSession;

    try {
      session = await store.beginAbort(id, ownerId);
    } catch (error) {
      return mapStoreError(error);
    }

    await storage.abortUpload({
      storageUploadId: session.storageUploadId,
      videoS3Key: session.videoS3Key
    });
  },
  assertReadyForUse: async (
    ownerId,
    videoS3Key,
    { allowLegacy, acceptedContentTypes, maxSizeBytes }
  ) => {
    try {
      await store.assertOwnerActive(ownerId);
    } catch (error) {
      return mapStoreError(error);
    }

    const session = await store.findForOwnerKey(ownerId, videoS3Key);

    if (!session) {
      if (allowLegacy) {
        return;
      }

      throw new ManagedUploadServiceError(
        409,
        'UPLOAD_CONFIRMATION_REQUIRED',
        'Upload this file again before creating a post.'
      );
    }

    if (session.status !== 'COMPLETED') {
      throw new ManagedUploadServiceError(
        409,
        'UPLOAD_NOT_READY',
        'Wait for the upload to finish before creating a post.'
      );
    }

    if (
      acceptedContentTypes &&
      !acceptedContentTypes.some(
        (acceptedContentType) =>
          normalizeContentType(acceptedContentType) === normalizeContentType(session.contentType)
      )
    ) {
      throw new ManagedUploadServiceError(
        415,
        'UPLOAD_CONTENT_TYPE_NOT_ALLOWED',
        'This upload type cannot be used here.'
      );
    }

    if (maxSizeBytes !== undefined && session.sizeBytes > maxSizeBytes) {
      throw new ManagedUploadServiceError(
        413,
        'UPLOAD_FILE_TOO_LARGE',
        'This upload is larger than allowed for this use.'
      );
    }
  },
  prepareOwnerDeletion: async (ownerId) => {
    await store.beginOwnerDeletion(ownerId);
    const currentTime = now();
    let openSessions = await store.listOpenForOwner(ownerId);

    for (const session of openSessions) {
      if (session.status === 'COMPLETING') {
        await reconcileCompletion(session);
      }
    }

    openSessions = await store.listOpenForOwner(ownerId);
    const freshCompletion = openSessions.find((session) => {
      if (session.status !== 'COMPLETING' || !session.operationStartedAt) {
        return false;
      }

      return (
        currentTime.getTime() - Date.parse(session.operationStartedAt) <
        completionDrainSeconds * 1000
      );
    });

    if (freshCompletion) {
      throw new ManagedUploadServiceError(
        409,
        'ACCOUNT_UPLOADS_DRAINING',
        'An upload is still being finalized. Please retry account deletion shortly.'
      );
    }

    const knownStorageIds = new Set<string>();
    for (const session of openSessions) {
      knownStorageIds.add(session.storageUploadId);
      await storage.abortUpload({
        storageUploadId: session.storageUploadId,
        videoS3Key: session.videoS3Key
      });
      await store.markAborted(session.id);
    }

    for (const upload of await storage.listUploadsForOwner(ownerId)) {
      if (knownStorageIds.has(upload.storageUploadId)) {
        continue;
      }

      await storage.abortUpload({
        storageUploadId: upload.storageUploadId,
        videoS3Key: upload.videoS3Key
      });
    }
  },
  finishOwnerDeletion: (ownerId) => store.finishOwnerDeletion(ownerId),
  sweepExpiredSessions: async ({ limit = defaultExpiredUploadSweepLimit } = {}) => {
    const currentTime = now().getTime();
    const result: ExpiredUploadSweepResult = { retired: 0, failed: 0 };

    // First settle COMPLETING sessions whose completion started at least the
    // drain time ago: each ends COMPLETED or goes back to UPLOADING, so the
    // expiry loop below can retire it now or in the next sweep. Each loop takes
    // its own batch of at most `limit`, so settling can never starve expiry
    // cleanup; one sweep touches at most 2 * limit sessions.
    const startedBefore = new Date(
      currentTime - completionDrainSeconds * 1000
    ).toISOString();

    for (const session of await store.listStaleCompleting({ startedBefore, limit })) {
      try {
        await settleStaleCompletion(session);
      } catch {
        result.failed += 1;
      }
    }

    // An expired session can no longer issue parts or begin completion, so only
    // an abort can still change it. The grace period covers requests that
    // passed the expiry check just before the deadline.
    const expiredBefore = new Date(
      currentTime - expiredSessionGraceSeconds * 1000
    ).toISOString();

    for (const session of await store.listExpiredUploading({ expiredBefore, limit })) {
      try {
        // Abort first: if retiring fails, the next sweep repeats an idempotent
        // abort instead of leaving an R2 upload with no session row.
        await storage.abortUpload({
          storageUploadId: session.storageUploadId,
          videoS3Key: session.videoS3Key
        });
        if (await store.retireExpired({ id: session.id, expiredBefore })) {
          result.retired += 1;
        }
      } catch {
        result.failed += 1;
      }
    }

    // Completed uploads no post names. Only database work: the files are
    // deleted later by post media retention's released-file cleanup.
    if (store.releaseUnusedCompleted) {
      result.released = 0;
      try {
        const { released } = await store.releaseUnusedCompleted({
          completedBefore: unusedUploadReleaseCutoff(now()).toISOString()
        });
        result.released = released;
        if (released > 0) console.log('Unused uploads released for deletion', { count: released });
      } catch (error) {
        result.failed += 1;
        reportMonitoringError(error, { operation: 'scheduler.uploadSweep' });
      }
    }

    return result;
  }
  };
};
