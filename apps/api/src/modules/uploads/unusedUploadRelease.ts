import { randomUUID } from 'node:crypto';
import { Prisma } from '@prisma/client';

/**
 * Completed uploads that no post uses.
 *
 * A finished upload (a COMPLETED managed upload session) is normally named by
 * a post, and post media retention deletes its file after the post finished.
 * An upload that never reached a post (the member gave up before sending, an
 * AI caption clip or frame, an abandoned draft) used to stay in storage until
 * the account was deleted. This hands such a file to the released-file
 * cleanup that already serves deleted posts (ReleasedPostMedia, see
 * postMediaRetention.ts): it records the file as released once its upload
 * completed `unusedUploadReleaseDays` ago and no post of the owner names it.
 * That sweep then waits its own day of grace, checks again under the owner
 * lock that no post names the file (a post made in between keeps the file
 * and drops the record), deletes the object and keeps the record as a
 * tombstone, so a later post that names the file is refused with
 * `409 UPLOAD_MEDIA_EXPIRED` instead of pointing at a missing file. The
 * session row stays, like the session of a post's file after retention.
 *
 * Each completed session is looked at once, in completion order, after a
 * cursor stored in BackgroundJobCursor. Every step is idempotent (the insert
 * skips a file already recorded; the cursor moves only from the value this
 * run read), so two API instances running it at once at worst repeat a
 * batch.
 */

// Owner decision 2026-12-03: a week, the same as post media retention, so a
// member who uploads and schedules or finishes a draft days later is never
// hurt. With the day of grace the file is deleted 8 days after its upload
// completed. The app drops a draft's upload receipt on
// UPLOAD_MEDIA_EXPIRED and uploads the clip again on the next send.
export const unusedUploadReleaseDays = 7;
export const unusedUploadReleaseBatchSize = 200;
export const unusedUploadReleaseMaxBatchesPerRun = 5;
export const unusedUploadReleaseJobName = 'unused-upload-release';

const dayMs = 24 * 60 * 60 * 1000;

// Uploads completed strictly before the cutoff may be released.
export const unusedUploadReleaseCutoff = (now: Date) =>
  new Date(now.getTime() - unusedUploadReleaseDays * dayMs);

export type UnusedUploadReleaseResult = { checked: number; released: number };

export type UnusedUploadReleaseClient = {
  $queryRaw: <T = unknown>(query: Prisma.Sql) => Promise<T>;
};

type SessionCursor = { completedAt: string; id: string };

const readCursor = (value: string | null | undefined): SessionCursor | undefined => {
  if (!value) return undefined;
  const separator = value.indexOf('|');
  if (separator <= 0) return undefined;
  const completedAt = value.slice(0, separator);
  const id = value.slice(separator + 1);
  return Number.isFinite(Date.parse(completedAt)) && id ? { completedAt, id } : undefined;
};

const writeCursor = ({ completedAt, id }: SessionCursor) => `${completedAt}|${id}`;

// Every file post `p` names: video, unused portrait copy, cover, thumbnail
// and each value of the platform video map (the keys of postFileKeysSql in
// prismaPostRepository.ts, plus the unused portrait column). NULL elements
// never match.
const postFileKeysSql = Prisma.raw(`(ARRAY[p."videoS3Key", p."portraitVideoS3Key", p."coverImageS3Key", p."thumbnailS3Key"]
    || ARRAY(SELECT platformVideo.value FROM jsonb_each_text(
      CASE WHEN jsonb_typeof(p."platformVideoS3Keys") = 'object'
        THEN p."platformVideoS3Keys" ELSE '{}'::jsonb END) AS platformVideo))`);

/**
 * Releases, at most `limit` completed sessions at a time and at most
 * `maxBatches` batches, the files of uploads that completed before
 * `completedBefore` and that no post of the owner names. Returns how many
 * sessions were looked at and how many files were released.
 */
export const createPrismaUnusedUploadRelease = (
  prisma: UnusedUploadReleaseClient,
  // The cursor row; tests use their own.
  { jobName = unusedUploadReleaseJobName }: { jobName?: string } = {}
) =>
  async ({ completedBefore, limit = unusedUploadReleaseBatchSize, maxBatches = unusedUploadReleaseMaxBatchesPerRun }: {
    completedBefore: string;
    limit?: number;
    maxBatches?: number;
  }): Promise<UnusedUploadReleaseResult> => {
    const batchSize = Math.max(1, Math.floor(limit));
    const result: UnusedUploadReleaseResult = { checked: 0, released: 0 };
    for (let batch = 0; batch < Math.max(1, Math.floor(maxBatches)); batch += 1) {
      const stored = (await prisma.$queryRaw<Array<{ cursor: string | null }>>(Prisma.sql`
        SELECT "cursor" FROM "BackgroundJobCursor" WHERE "name" = ${jobName}`))[0]?.cursor ?? null;
      const after = readCursor(stored);
      const afterCondition = after
        ? Prisma.sql`AND (s."completedAt", s."id") > (timezone('UTC', ${after.completedAt}::timestamptz), ${after.id})`
        : Prisma.empty;
      // Completed sessions in completion order; timestamps are UTC without
      // time zone.
      const sessions = await prisma.$queryRaw<Array<{ id: string; completedAt: Date }>>(Prisma.sql`
        SELECT s."id", s."completedAt"
        FROM "ManagedUploadSession" s
        WHERE s."status" = 'COMPLETED' AND s."completedAt" IS NOT NULL
          AND s."completedAt" < timezone('UTC', ${completedBefore}::timestamptz)
          ${afterCondition}
        ORDER BY s."completedAt", s."id"
        LIMIT ${batchSize}`);
      if (sessions.length === 0) break;

      // Files of these sessions that no post of the owner names, of an owner
      // that still exists and is not being deleted (account deletion removes
      // those files). A file already recorded (released by a deleted post,
      // or claimed) keeps its record.
      const released = await prisma.$queryRaw<Array<{ id: string }>>(Prisma.sql`
        INSERT INTO "ReleasedPostMedia" ("id", "userId", "storageKey", "releasedAt")
        SELECT candidate."releaseId", s."ownerId", s."videoS3Key", timezone('UTC', now())
        FROM (VALUES ${Prisma.join(sessions.map((session) =>
          Prisma.sql`(${session.id}, ${randomUUID()})`))}) AS candidate("sessionId", "releaseId")
        JOIN "ManagedUploadSession" s ON s."id" = candidate."sessionId"
        WHERE s."status" = 'COMPLETED'
          AND EXISTS (SELECT 1 FROM "User" owner WHERE owner."id" = s."ownerId")
          AND EXISTS (
            SELECT 1 FROM "ManagedUploadOwner" uploadOwner
            WHERE uploadOwner."ownerId" = s."ownerId" AND uploadOwner."status" = 'ACTIVE')
          AND NOT EXISTS (
            SELECT 1 FROM "Post" p
            WHERE p."userId" = s."ownerId" AND s."videoS3Key" = ANY(${postFileKeysSql}))
          AND NOT EXISTS (
            SELECT 1 FROM "LinkInBioImage" image WHERE image."storageKey" = s."videoS3Key")
        ON CONFLICT ("userId", "storageKey") DO NOTHING
        RETURNING "id"`);

      const last = sessions.at(-1)!;
      const next = writeCursor({ completedAt: last.completedAt.toISOString(), id: last.id });
      // Moves only from the value read above; another instance that moved it
      // meanwhile wins and this batch was a harmless repeat.
      await prisma.$queryRaw(Prisma.sql`
        INSERT INTO "BackgroundJobCursor" ("name", "cursor", "updatedAt")
        VALUES (${jobName}, ${next}, timezone('UTC', now()))
        ON CONFLICT ("name") DO UPDATE SET "cursor" = EXCLUDED."cursor", "updatedAt" = EXCLUDED."updatedAt"
          WHERE "BackgroundJobCursor"."cursor" IS NOT DISTINCT FROM ${stored}::text
        RETURNING "name"`);

      result.checked += sessions.length;
      result.released += released.length;
      if (sessions.length < batchSize) break;
    }
    return result;
  };
